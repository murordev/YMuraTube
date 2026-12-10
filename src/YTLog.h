#ifdef __OBJC__
#import <Foundation/Foundation.h>
void YTLogWrite(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
void YTLogWriteNow(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *YTLogPath(void);
void YTLogClear(void);
#ifdef YT_NO_LOG
#ifndef YT_LOG_KEEP_NSLOG
#define NSLog(...) ((void)0)
#endif
#define YTLogWrite(...) ((void)0)
#define YTLogWriteNow(...) ((void)0)
#else
#ifndef YT_LOG_KEEP_NSLOG
#define NSLog(...) YTLogWrite(__VA_ARGS__)
#endif
#endif
#endif 
