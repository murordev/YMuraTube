#import <Foundation/Foundation.h>
extern NSString *const YTAuthChangedNotification;
@interface YTAuth : NSObject
+ (void)restore;
+ (BOOL)isSignedIn;
+ (NSString *)refreshToken;
+ (NSString *)accessToken;
+ (void)signOut;
#pragma mark Вход по коду
@property (nonatomic, readonly) NSString *userCode;
+ (NSString *)beginDeviceFlow;
+ (NSInteger)pollDeviceFlow;
+ (NSTimeInterval)pollInterval;
@end
