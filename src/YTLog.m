#import "YTLog.h"
#undef NSLog
#undef YTLogWrite
#undef YTLogWriteNow
#ifdef YT_NO_LOG
NSString *YTLogPath(void) {
    return @"";
}
void YTLogClear(void) {
}
void YTLogWrite(NSString *format, ...) {
}
void YTLogWriteNow(NSString *format, ...) {
}
#else
static const unsigned long long YTLogLimit = 512 * 1024;
static NSString *YTLogFolder(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                                                         NSUserDomainMask, YES);
    return [paths objectAtIndex:0];
}
NSString *YTLogPath(void) {
    return [YTLogFolder() stringByAppendingPathComponent:@"youtube.log"];
}
static NSString *YTLogPreviousPath(void) {
    return [YTLogFolder() stringByAppendingPathComponent:@"youtube-prev.log"];
}
static dispatch_queue_t YTLogQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("ru.ymuratube.app.log", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}
static NSDateFormatter *YTLogClock(void) {
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[NSDateFormatter alloc] init];
        [formatter setDateFormat:@"HH:mm:ss.SSS"];
    });
    return formatter;
}
void YTLogClear(void) {
    dispatch_sync(YTLogQueue(), ^{
        NSFileManager *manager = [NSFileManager defaultManager];
        [manager removeItemAtPath:YTLogPath() error:NULL];
        [manager removeItemAtPath:YTLogPreviousPath() error:NULL];
    });
}
static void YTLogAppend(NSString *message) {
    @autoreleasepool {
        NSString *line = [NSString stringWithFormat:@"%@ %@\n",
                          [YTLogClock() stringFromDate:[NSDate date]], message];
        NSFileManager *manager = [NSFileManager defaultManager];
        NSString *path = YTLogPath();
        if (![manager fileExistsAtPath:path]) {
            [manager createFileAtPath:path contents:nil attributes:nil];
        }
        NSFileHandle *file = [NSFileHandle fileHandleForWritingAtPath:path];
        if (file == nil) {
            return;
        }
        unsigned long long size = [file seekToEndOfFile];
        [file writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [file closeFile];
        if (size + [line length] < YTLogLimit) {
            return;
        }
        [manager removeItemAtPath:YTLogPreviousPath() error:NULL];
        [manager moveItemAtPath:path toPath:YTLogPreviousPath() error:NULL];
    }
}
void YTLogWrite(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    NSLog(@"%@", message);
    dispatch_async(YTLogQueue(), ^{
        YTLogAppend(message);
    });
}
void YTLogWriteNow(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    NSLog(@"%@", message);
    dispatch_sync(YTLogQueue(), ^{
        YTLogAppend(message);
    });
}
#endif
