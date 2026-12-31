#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol PjsipBridgeDelegate <NSObject>
- (void)bridgeRegistrationChanged:(NSInteger)statusCode active:(BOOL)active;
- (void)bridgeIncomingCallFrom:(NSString *)number;
- (void)bridgeCallStateChanged:(NSInteger)state; // pjsip_inv_state raw value
- (void)bridgeReceivedMessage:(NSString *)text;
- (void)bridgeError:(NSString *)message;
@end

/// Thin Objective-C++ wrapper over PJSUA2 (PJSIP 2.18 XCFramework via SPM).
/// All delegate callbacks are delivered on the main queue.
@interface PjsipBridge : NSObject
@property (nonatomic, weak, nullable) id<PjsipBridgeDelegate> delegate;
- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                        host:(NSString *)host
                        port:(NSInteger)port
                 displayName:(NSString *)displayName;
- (void)unregister;
- (void)makeCallToNumber:(NSString *)number;
- (void)answerCall;
- (void)hangupCall;
- (void)setMuted:(BOOL)muted;
- (void)setHeld:(BOOL)held;
- (void)sendDTMF:(NSString *)digits;
- (void)sendMessage:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
