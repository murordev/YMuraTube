#import <Foundation/Foundation.h>
@protocol YTScriptEngine <NSObject>
- (NSString *)evaluate:(NSString *)script error:(NSString **)error;
- (BOOL)setGlobal:(NSString *)name utf8:(NSData *)bytes;
- (void)collect;
- (NSString *)censusNote;
@end
@interface YTJSEngine : NSObject <YTScriptEngine>
+ (BOOL)available;
+ (YTJSEngine *)engine;
@end
