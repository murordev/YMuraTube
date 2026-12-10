#import "YTJSEngine.h"
@interface YTQuickJS : NSObject <YTScriptEngine>
+ (YTQuickJS *)engine;
@property (copy) NSString *bytecodePath;
@end
