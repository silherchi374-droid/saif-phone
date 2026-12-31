#import "PjsipBridge.h"
#import <AVFoundation/AVFoundation.h>
#include <pjsua2.hpp>
#include <memory>
#include <string>

using namespace pj;

static void onMain(void (^block)(void)) {
    dispatch_async(dispatch_get_main_queue(), block);
}

@class PjsipBridgeImpl;

namespace {

struct SaifCall : Call {
    PjsipBridgeImpl *owner = nullptr;
    explicit SaifCall(Account &acc, int callId = PJSUA_INVALID_ID) : Call(acc, callId) {}
    void onCallState(OnCallStateParam &prm) override;
    void onCallMediaState(OnCallMediaStateParam &prm) override;
};

struct SaifAccount : Account {
    PjsipBridgeImpl *owner = nullptr;
    void onRegState(OnRegStateParam &prm) override;
    void onIncomingCall(OnIncomingCallParam &prm) override;
    void onInstantMessage(OnInstantMessageParam &prm) override;
};

} // namespace

@interface PjsipBridgeImpl : NSObject {
@public
    Endpoint endpoint;
    std::unique_ptr<SaifAccount> account;
    std::unique_ptr<SaifCall> call;
    BOOL endpointStarted;
    NSString *host;
    NSInteger port;
    __weak id<PjsipBridgeDelegate> delegate;
}
@end

@implementation PjsipBridgeImpl
@end

namespace {

void SaifCall::onCallState(OnCallStateParam &) {
    CallInfo info = getInfo();
    NSInteger state = (NSInteger)info.state;
    PjsipBridgeImpl *o = owner;
    onMain(^{ [o->delegate bridgeCallStateChanged:state]; });
}

void SaifCall::onCallMediaState(OnCallMediaStateParam &) {
    CallInfo info = getInfo();
    for (unsigned i = 0; i < info.media.size(); i++) {
        if (info.media[i].type == PJMEDIA_TYPE_AUDIO &&
            info.media[i].status == PJSUA_CALL_MEDIA_ACTIVE) {
            AudioMedia audio = getAudioMedia(i);
            AudDevManager &mgr = Endpoint::instance().audDevManager();
            mgr.getCaptureDevMedia().startTransmit(audio);
            audio.startTransmit(mgr.getPlaybackDevMedia());
        }
    }
}

void SaifAccount::onRegState(OnRegStateParam &prm) {
    AccountInfo info = getInfo();
    NSInteger code = (NSInteger)prm.code;
    BOOL active = info.regIsActive;
    PjsipBridgeImpl *o = owner;
    onMain(^{ [o->delegate bridgeRegistrationChanged:code active:active]; });
}

void SaifAccount::onIncomingCall(OnIncomingCallParam &prm) {
    auto incoming = std::make_unique<SaifCall>(*this, prm.callId);
    incoming->owner = owner;
    CallInfo info = incoming->getInfo();
    std::string uri = info.remoteUri;
    owner->call = std::move(incoming);
    // Extract user part from "Name" <sip:number@host>
    NSString *full = [NSString stringWithUTF8String:uri.c_str()];
    NSString *number = full;
    NSRange sipRange = [full rangeOfString:@"sip:"];
    NSRange atRange = [full rangeOfString:@"@"];
    if (sipRange.location != NSNotFound && atRange.location != NSNotFound &&
        atRange.location > sipRange.location + 4) {
        number = [full substringWithRange:NSMakeRange(sipRange.location + 4,
                                                      atRange.location - sipRange.location - 4)];
    }
    PjsipBridgeImpl *o = owner;
    onMain(^{ [o->delegate bridgeIncomingCallFrom:number]; });
    // Ringing
    CallOpParam prm2;
    prm2.statusCode = PJSIP_SC_RINGING;
    try { owner->call->answer(prm2); } catch (...) {}
}

void SaifAccount::onInstantMessage(OnInstantMessageParam &prm) {
    NSString *text = [NSString stringWithUTF8String:prm.msgBody.c_str()];
    PjsipBridgeImpl *o = owner;
    onMain(^{ [o->delegate bridgeReceivedMessage:text]; });
}

} // namespace

@interface PjsipBridge ()
@property (nonatomic, strong) PjsipBridgeImpl *impl;
@end

@implementation PjsipBridge

- (instancetype)init {
    self = [super init];
    if (self) { _impl = [[PjsipBridgeImpl alloc] init]; }
    return self;
}

- (void)setDelegate:(id<PjsipBridgeDelegate>)delegate {
    _delegate = delegate;
    _impl->delegate = delegate;
}

- (void)fail:(NSString *)message {
    id<PjsipBridgeDelegate> d = self.delegate;
    onMain(^{ [d bridgeError:message]; });
}

- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                        host:(NSString *)host
                        port:(NSInteger)port
                 displayName:(NSString *)displayName {
    PjsipBridgeImpl *impl = self.impl;
    impl->host = [host copy];
    impl->port = port;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (!impl->endpointStarted) {
                impl->endpoint.libCreate();
                EpConfig cfg;
                cfg.uaConfig.maxCalls = 1;
                cfg.uaConfig.userAgent = "SaifPhone/1.0";
                // Weak-internet audio: echo cancellation, adaptive jitter
                // buffer (60-400 ms), 20 ms frames, VAD on to save uplink.
                cfg.medConfig.noVad = false;
                cfg.medConfig.ecTailLen = 200;
                cfg.medConfig.jbInit = 120;
                cfg.medConfig.jbMinPre = 60;
                cfg.medConfig.jbMaxPre = 240;
                cfg.medConfig.jbMax = 400;
                cfg.medConfig.ptime = 20;
                cfg.medConfig.quality = 8;
                impl->endpoint.libInit(cfg);
                TransportConfig transport;
                transport.port = 0;
                impl->endpoint.transportCreate(PJSIP_TRANSPORT_UDP, transport);
                impl->endpoint.libStart();
                // Weak internet first: Opus (low bitrate, FEC, PLC built
                // into the codec) preferred; G.711 PCMA/PCMU next because
                // the Infinix gateway speaks G.711 — negotiation falls
                // back to it automatically. Everything else off.
                CodecInfoVector2 codecs = impl->endpoint.codecEnum2();
                for (auto &codec : codecs) {
                    std::string id = codec.codecId;
                    pj_uint8_t priority = 0;
                    if (id.find("opus") != std::string::npos) priority = 255;
                    else if (id.find("PCMA") != std::string::npos) priority = 254;
                    else if (id.find("PCMU") != std::string::npos) priority = 253;
                    else if (id.find("G722") != std::string::npos) priority = 252;
                    impl->endpoint.codecSetPriority(id, priority);
                }
                impl->endpointStarted = YES;
            }
            if (impl->account) {
                impl->account->shutdown();
                impl->account.reset();
            }
            auto account = std::make_unique<SaifAccount>();
            account->owner = impl;
            AccountConfig ac;
            std::string hostPort = std::string([host UTF8String]) + ":" +
                                   std::to_string((long)port);
            ac.idUri = "\"" + std::string([displayName UTF8String]) + "\" <sip:" +
                       std::string([username UTF8String]) + "@" + hostPort + ">";
            ac.regConfig.registrarUri = "sip:" + hostPort;
            ac.regConfig.timeoutSec = 300;
            ac.sipConfig.authCreds.push_back(AuthCredInfo(
                "digest", "*", std::string([username UTF8String]), 0,
                std::string([password UTF8String])));
            ac.natConfig.iceEnabled = false;
            ac.natConfig.sdpNatRewriteUse = 0;
            ac.mediaConfig.transportConfig.port = 0;
            account->create(ac);
            impl->account = std::move(account);
        } catch (const Error &e) {
            [self fail:[NSString stringWithUTF8String:e.info(true).c_str()]];
        } catch (...) {
            [self fail:@"PJSIP registration failed"];
        }
    });
}

- (void)unregister {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (impl->account) impl->account->setRegistration(false);
        } catch (...) {}
    });
}

- (void)makeCallToNumber:(NSString *)number {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (!impl->account) { [self fail:@"Not registered"]; return; }
            auto call = std::make_unique<SaifCall>(*impl->account);
            call->owner = impl;
            std::string uri = "sip:" + std::string([number UTF8String]) + "@" +
                              std::string([impl->host UTF8String]) + ":" +
                              std::to_string((long)impl->port);
            CallOpParam prm(true);
            prm.opt.audioCount = 1;
            prm.opt.videoCount = 0;
            call->makeCall(uri, prm);
            impl->call = std::move(call);
        } catch (const Error &e) {
            [self fail:[NSString stringWithUTF8String:e.info(true).c_str()]];
        }
    });
}

- (void)answerCall {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (impl->call) {
                CallOpParam prm;
                prm.statusCode = PJSIP_SC_OK;
                prm.opt.audioCount = 1;
                prm.opt.videoCount = 0;
                impl->call->answer(prm);
            }
        } catch (...) {}
    });
}

- (void)hangupCall {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (impl->call) {
                CallOpParam prm;
                impl->call->hangup(prm);
                impl->call.reset();
            }
        } catch (...) { impl->call.reset(); }
    });
}

- (void)setMuted:(BOOL)muted {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (!impl->call) return;
            CallInfo info = impl->call->getInfo();
            for (unsigned i = 0; i < info.media.size(); i++) {
                if (info.media[i].type == PJMEDIA_TYPE_AUDIO &&
                    info.media[i].status == PJSUA_CALL_MEDIA_ACTIVE) {
                    AudioMedia audio = impl->call->getAudioMedia(i);
                    AudDevManager &mgr = Endpoint::instance().audDevManager();
                    if (muted) {
                        mgr.getCaptureDevMedia().stopTransmit(audio);
                    } else {
                        mgr.getCaptureDevMedia().startTransmit(audio);
                    }
                }
            }
        } catch (...) {}
    });
}

- (void)setHeld:(BOOL)held {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (!impl->call) return;
            CallOpParam prm;
            if (held) impl->call->setHold(prm);
            else impl->call->reinvite(prm);
        } catch (...) {}
    });
}

- (void)sendDTMF:(NSString *)digits {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (impl->call) impl->call->dialDtmf(std::string([digits UTF8String]));
        } catch (...) {}
    });
}

- (void)sendMessage:(NSString *)text {
    PjsipBridgeImpl *impl = self.impl;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            if (!impl->account) { [self fail:@"Not registered"]; return; }
            BuddyConfig bc;
            bc.uri = "sip:gateway@" + std::string([impl->host UTF8String]) + ":" +
                     std::to_string((long)impl->port);
            bc.subscribe = false;
            Buddy buddy;
            buddy.create(*impl->account, bc);
            SendInstantMessageParam prm;
            prm.content = std::string([text UTF8String]);
            buddy.sendInstantMessage(prm);
        } catch (const Error &e) {
            [self fail:[NSString stringWithUTF8String:e.info(true).c_str()]];
        }
    });
}

@end
