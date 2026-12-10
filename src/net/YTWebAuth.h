#import <Foundation/Foundation.h>
extern NSString *const YTWebAuthChangedNotification;
@interface YTWebAuth : NSObject
+ (BOOL)isSignedIn;
+ (NSString *)authorizationForOrigin:(NSString *)origin;
+ (NSString *)loginUrl;
+ (void)signOut;
+ (void)keepSession;
+ (void)restoreSession;
+ (void)completeLoginInfo;
+ (NSString *)sessionReport;
@end
