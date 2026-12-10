#import "YTImageLoader.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import "YTHttp.h"
#import "YTSettings.h"
#import "YTMemoryCensus.h"
static NSString *const YTImageTag = @"YTImageRequestedUrl";
static BOOL YTSmallMemory(void) {
    static BOOL small = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        unsigned long long memory = [[NSProcessInfo processInfo] physicalMemory];
        small = memory < 768ULL * 1024 * 1024;
        NSLog(@"[YouTube/Превью] Памяти у устройства %llu МБ — бережный путь %@",
              memory / 1024 / 1024, small ? @"включён" : @"не нужен");
    });
    return small;
}
static CGFloat YTMaxDecodeWidth(void) {
    return YTSmallMemory() ? 640.0 : 1280.0;
}
#pragma mark - Очередь с разбором с конца
@interface YTImageQueue : NSObject {
    NSMutableArray *_stack;
    NSCondition *_condition;
}
- (id)initWithThreads:(NSInteger)threads;
- (void)push:(void (^)(void))block;
@end
@implementation YTImageQueue
- (id)initWithThreads:(NSInteger)threads {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _stack = [[NSMutableArray alloc] init];
    _condition = [[NSCondition alloc] init];
    for (NSInteger i = 0; i < threads; i++) {
        [NSThread detachNewThreadSelector:@selector(work) toTarget:self withObject:nil];
    }
    return self;
}
- (void)push:(void (^)(void))block {
    [_condition lock];
    [_stack addObject:[block copy]];
    [_condition signal];
    [_condition unlock];
}
- (void)work {
    while (YES) {
        @autoreleasepool {
            void (^job)(void) = nil;
            [_condition lock];
            while ([_stack count] == 0) {
                [_condition wait];
            }
            job = [_stack lastObject];
            [_stack removeLastObject];
            [_condition unlock];
            if (job != nil) {
                job();
            }
        }
    }
}
@end
@implementation UIImageView (YTImageTarget)
@end
#pragma mark - Загрузчик
@implementation YTImageLoader
+ (NSCache *)cache {
    static NSCache *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        unsigned long long memory = [[NSProcessInfo processInfo] physicalMemory];
        unsigned long long divisor = memory < 300ULL * 1024 * 1024
            ? 64 : (YTSmallMemory() ? 32 : 12);
        NSUInteger limit = (NSUInteger)(memory / divisor);
        [cache setTotalCostLimit:MAX(limit, 4 * 1024 * 1024)];
        [cache setDelegate:[self tally]];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(memoryCensus:)
                                                     name:YTMemoryCensusNotification
                                                   object:nil];
    });
    return cache;
}
+ (YTCacheTally *)tally {
    static YTCacheTally *tally = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tally = [[YTCacheTally alloc] init]; });
    return tally;
}
+ (void)memoryCensus:(NSNotification *)note {
    [[[note userInfo] objectForKey:YTMemoryCensusNotesKey] addObject:
        [NSString stringWithFormat:@"кеш превью %@ (предел %.0f МБ)", [[self tally] summary],
         [[self cache] totalCostLimit] / 1048576.0]];
}
+ (NSMutableSet *)exhausted {
    static NSMutableSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = [[NSMutableSet alloc] init]; });
    return set;
}
+ (id)lockFor:(NSString *)url {
    static NSMutableDictionary *locks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ locks = [[NSMutableDictionary alloc] init]; });
    @synchronized (locks) {
        id lock = [locks objectForKey:url];
        if (lock == nil) {
            lock = [[NSObject alloc] init];
            [locks setObject:lock forKey:url];
        }
        return lock;
    }
}
+ (YTImageQueue *)queue {
    static YTImageQueue *queue = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUInteger cores = [[NSProcessInfo processInfo] activeProcessorCount];
        NSInteger threads = 2;
        if (cores > 1 && !YTSmallMemory()) {
            threads = MAX(6, MIN(8, (NSInteger)cores));
        }
        NSLog(@"[YouTube/Превью] Потоков загрузки: %ld", (long)threads);
        queue = [[YTImageQueue alloc] initWithThreads:threads];
    });
    return queue;
}
#pragma mark Кеш
+ (UIImage *)cachedFor:(NSString *)url pixelWidth:(CGFloat)width {
    UIImage *image = [[self cache] objectForKey:url];
    if (image == nil) {
        return nil;
    }
    CGFloat have = CGImageGetWidth([image CGImage]);
    if (have >= width) {
        return image;
    }
    @synchronized ([self exhausted]) {
        return [[self exhausted] containsObject:url] ? image : nil;
    }
}
#pragma mark Адрес
+ (NSString *)sized:(NSString *)url pixelWidth:(CGFloat)width {
    if ([url rangeOfString:@"ggpht.com"].location != NSNotFound ||
        [url rangeOfString:@"googleusercontent.com"].location != NSNotFound) {
        NSRange wMarker = [url rangeOfString:@"=w" options:NSBackwardsSearch];
        if (wMarker.location != NSNotFound) {
            NSInteger side = 120;
            if (width > 300) { side = 544; }
            else if (width > 120) { side = 240; }
            return [NSString stringWithFormat:@"%@=w%ld-h%ld-l90-rj",
                    [url substringToIndex:wMarker.location], (long)side, (long)side];
        }
        NSRange marker = [url rangeOfString:@"=s" options:NSBackwardsSearch];
        if (marker.location == NSNotFound) {
            return url;
        }
        NSInteger side = 88;
        if (width > 300) { side = 544; }
        else if (width > 176) { side = 240; }
        else if (width > 88) { side = 176; }
        return [NSString stringWithFormat:@"%@=s%ld-c-k-c0x00ffffff-no-rj",
                [url substringToIndex:marker.location], (long)side];
    }
    if ([url rangeOfString:@"ytimg.com"].location == NSNotFound) {
        return url;
    }
    NSString *step = @"hqdefault";
    if (width <= 120) { step = @"default"; }
    else if (width <= 320) { step = @"mqdefault"; }
    NSRange folder = [url rangeOfString:@"/vi/"];
    if (folder.location == NSNotFound) {
        folder = [url rangeOfString:@"/vi_webp/"];
    }
    if (folder.location == NSNotFound) {
        folder = [url rangeOfString:@"/vi_lc/"];
    }
    if (folder.location == NSNotFound) {
        return url;
    }
    NSString *rest = [url substringFromIndex:folder.location + folder.length];
    NSRange next = [rest rangeOfString:@"/"];
    if (next.location == NSNotFound) {
        return url;
    }
    NSString *videoId = [rest substringToIndex:next.location];
    if ([videoId length] == 0) {
        return url;
    }
    return [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/%@.jpg", videoId, step];
}
#pragma mark Кеш разобранных кадров
static const NSUInteger YTFrameCacheLimit = 32 * 1024 * 1024;
static void YTFrameDataRelease(void *info, const void *data, size_t size) {
    if (info != NULL) {
        CFRelease((CFDataRef)info);
    }
}
+ (NSString *)frameDirectory {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = [NSSearchPathForDirectoriesInDomains(
            NSCachesDirectory, NSUserDomainMask, YES) lastObject];
        path = [caches stringByAppendingPathComponent:@"frames"];
        [[NSFileManager defaultManager] createDirectoryAtPath:path
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^{
            [self trimFrames];
        });
    });
    return path;
}
+ (NSString *)frameKeyFor:(NSString *)address width:(CGFloat)width {
    NSString *full = [NSString stringWithFormat:@"%@@%ld", address, (long)width];
    const char *bytes = [full UTF8String];
    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(bytes, (CC_LONG)strlen(bytes), digest);
    NSMutableString *name = [NSMutableString stringWithCapacity:40];
    for (NSUInteger i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [name appendFormat:@"%02x", digest[i]];
    }
    return name;
}
+ (UIImage *)frameFor:(NSString *)address width:(CGFloat)width {
    if (!YTSmallMemory()) {
        return nil;
    }
    NSTimeInterval started = CFAbsoluteTimeGetCurrent();
    NSString *key = [self frameKeyFor:address width:width];
    NSString *directory = [self frameDirectory];
    NSString *sizePath = [directory stringByAppendingPathComponent:
        [key stringByAppendingPathExtension:@"size"]];
    NSString *size = [NSString stringWithContentsOfFile:sizePath
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    NSArray *parts = [size componentsSeparatedByString:@"x"];
    if ([parts count] != 2) {
        return nil;
    }
    size_t pixelWidth = (size_t)[[parts objectAtIndex:0] integerValue];
    size_t pixelHeight = (size_t)[[parts objectAtIndex:1] integerValue];
    if (pixelWidth == 0 || pixelHeight == 0) {
        return nil;
    }
    NSString *path = [directory stringByAppendingPathComponent:
        [key stringByAppendingPathExtension:@"rgb555"]];
    NSData *data = [NSData dataWithContentsOfFile:path
                                          options:NSDataReadingMappedIfSafe
                                            error:NULL];
    size_t stride = pixelWidth * 2;
    if ([data length] != stride * pixelHeight) {
        return nil;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithData(
        (void *)CFBridgingRetain(data), [data bytes], [data length],
        YTFrameDataRelease);
    if (provider == NULL) {
        return nil;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef frame = CGImageCreate(
        pixelWidth, pixelHeight, 5, 16, stride, space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder16Little,
        provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    if (frame == NULL) {
        return nil;
    }
    UIImage *image = [UIImage imageWithCGImage:frame];
    CGImageRelease(frame);
    [self recordFrame:CFAbsoluteTimeGetCurrent() - started];
    return image;
}
static NSInteger YTFrameCount = 0;
static NSTimeInterval YTFrameSeconds = 0;
+ (void)recordFrame:(NSTimeInterval)seconds {
    @synchronized (self) {
        YTFrameCount++;
        YTFrameSeconds += seconds;
        if (YTFrameCount < 10) {
            return;
        }
        NSLog(@"[YouTube/Превью] %ld готовых кадров из своего кеша, "
              @"на картинку %ld мс",
              (long)YTFrameCount, (long)(YTFrameSeconds * 1000 / YTFrameCount));
        YTFrameCount = 0;
        YTFrameSeconds = 0;
    }
}
+ (void)storeFrame:(UIImage *)image for:(NSString *)address width:(CGFloat)width {
    if (!YTSmallMemory() || image == nil) {
        return;
    }
    CGImageRef frame = [image CGImage];
    if (frame == NULL ||
        CGImageGetBitsPerComponent(frame) != 5 ||
        CGImageGetBitsPerPixel(frame) != 16 ||
        CGImageGetBytesPerRow(frame) != CGImageGetWidth(frame) * 2) {
        return;
    }
    CGDataProviderRef provider = CGImageGetDataProvider(frame);
    if (provider == NULL) {
        return;
    }
    CFDataRef pixels = CGDataProviderCopyData(provider);
    if (pixels == NULL) {
        return;
    }
    NSString *key = [self frameKeyFor:address width:width];
    NSString *directory = [self frameDirectory];
    NSString *path = [directory stringByAppendingPathComponent:
        [key stringByAppendingPathExtension:@"rgb555"]];
    NSString *sizePath = [directory stringByAppendingPathComponent:
        [key stringByAppendingPathExtension:@"size"]];
    if ([(__bridge NSData *)pixels writeToFile:path atomically:YES]) {
        [[NSString stringWithFormat:@"%lux%lu",
            (unsigned long)CGImageGetWidth(frame),
            (unsigned long)CGImageGetHeight(frame)]
            writeToFile:sizePath atomically:YES
               encoding:NSUTF8StringEncoding error:NULL];
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            NSLog(@"[YouTube/Превью] Кеш кадров пишется: %lu×%lu, %lu КБ на кадр, "
                  @"каталог %@",
                  (unsigned long)CGImageGetWidth(frame),
                  (unsigned long)CGImageGetHeight(frame),
                  (unsigned long)(CFDataGetLength(pixels) / 1024),
                  directory);
        });
    }
    CFRelease(pixels);
    static NSInteger stored = 0;
    BOOL trim = NO;
    @synchronized (self) {
        stored++;
        if (stored >= 64) {
            stored = 0;
            trim = YES;
        }
    }
    if (trim) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^{
            [self trimFrames];
        });
    }
}
+ (void)trimFrames {
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *directory = [self frameDirectory];
    NSArray *names = [manager contentsOfDirectoryAtPath:directory error:NULL];
    NSMutableArray *files = [NSMutableArray array];
    unsigned long long total = 0;
    for (NSString *name in names) {
        NSString *path = [directory stringByAppendingPathComponent:name];
        NSDictionary *attributes = [manager attributesOfItemAtPath:path error:NULL];
        if (attributes == nil) {
            continue;
        }
        unsigned long long size = [attributes fileSize];
        total += size;
        [files addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            path, @"path",
            [attributes fileModificationDate] ?: [NSDate distantPast], @"date",
            [NSNumber numberWithUnsignedLongLong:size], @"size",
            nil]];
    }
    if (total <= YTFrameCacheLimit) {
        return;
    }
    [files sortUsingComparator:^NSComparisonResult(id first, id second) {
        return [[first objectForKey:@"date"] compare:[second objectForKey:@"date"]];
    }];
    NSUInteger dropped = 0;
    for (NSDictionary *file in files) {
        if (total <= YTFrameCacheLimit) {
            break;
        }
        if ([manager removeItemAtPath:[file objectForKey:@"path"] error:NULL]) {
            total -= [[file objectForKey:@"size"] unsignedLongLongValue];
            dropped++;
        }
    }
    NSLog(@"[YouTube/Превью] Кеш кадров подрезан: выброшено %lu файлов, "
          @"осталось %lu МБ",
          (unsigned long)dropped, (unsigned long)(total / 1024 / 1024));
}
+ (UIImage *)decode:(NSData *)data pixelWidth:(CGFloat)width {
    CGImageSourceRef source =
        CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL) {
        return nil;
    }
    NSDictionary *options = [NSDictionary dictionaryWithObjectsAndKeys:
        (id)kCFBooleanTrue, (id)kCGImageSourceCreateThumbnailFromImageAlways,
        [NSNumber numberWithInt:(int)width], (id)kCGImageSourceThumbnailMaxPixelSize,
        nil];
    CGImageRef thumbnail =
        CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (thumbnail == NULL) {
        return nil;
    }
    UIImage *image = nil;
    if (YTSmallMemory()) {
        image = [self repack16bit:thumbnail];
    }
    if (image == nil) {
        image = [UIImage imageWithCGImage:thumbnail];
    }
    CGImageRelease(thumbnail);
    return image;
}
+ (UIImage *)repack16bit:(CGImageRef)source {
    size_t width = CGImageGetWidth(source);
    size_t height = CGImageGetHeight(source);
    if (width == 0 || height == 0) {
        return nil;
    }
    CGImageAlphaInfo alpha = CGImageGetAlphaInfo(source);
    BOOL opaque = (alpha == kCGImageAlphaNone ||
                   alpha == kCGImageAlphaNoneSkipFirst ||
                   alpha == kCGImageAlphaNoneSkipLast);
    if (!opaque) {
        return nil;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        NULL, width, height, 5, width * 2, space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder16Little);
    CGColorSpaceRelease(space);
    if (context == NULL) {
        return nil;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGImageRef packed = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (packed == NULL) {
        return nil;
    }
    UIImage *image = [UIImage imageWithCGImage:packed];
    CGImageRelease(packed);
    return image;
}
#pragma mark Замеры
static NSInteger YTLoadedCount = 0;
static NSInteger YTBatchCount = 0;
static NSTimeInterval YTLoadedSeconds = 0;
static NSTimeInterval YTNetSeconds = 0;
static NSTimeInterval YTWaitSeconds = 0;
static NSTimeInterval YTBatchStarted = 0;
static long long YTLoadedBytes = 0;
static NSInteger YTLastTrustChecks = 0;
static NSTimeInterval YTLastTrustSeconds = 0;
+ (void)recordStarted:(NSTimeInterval)started
              headers:(NSTimeInterval)headers
           downloaded:(NSTimeInterval)downloaded
                bytes:(NSUInteger)bytes {
    @synchronized (self) {
        NSTimeInterval now = CFAbsoluteTimeGetCurrent();
        if (YTBatchCount == 0) {
            YTBatchStarted = started;
        }
        YTLoadedCount++;
        YTBatchCount++;
        YTLoadedSeconds += now - started;
        YTNetSeconds += downloaded - started;
        YTLoadedBytes += bytes;
        if (headers > started) {
            YTWaitSeconds += headers - started;
        }
        if (YTBatchCount < 25) {
            return;
        }
        NSTimeInterval wall = now - YTBatchStarted;
        long perSecond = wall > 0 ? (long)(YTBatchCount / wall) : 0;
        NSInteger checks = [YTHttp trustChecks];
        NSTimeInterval checkSeconds = [YTHttp trustSeconds];
        NSInteger checksNow = checks - YTLastTrustChecks;
        NSTimeInterval checkNow = checkSeconds - YTLastTrustSeconds;
        YTLastTrustChecks = checks;
        YTLastTrustSeconds = checkSeconds;
        NSString *trust = checksNow > 0
            ? [NSString stringWithFormat:@"; проверок цепочки %ld по %ld мс",
                   (long)checksNow, (long)(checkNow * 1000 / checksNow)]
            : @"";
        NSLog(@"[YouTube/Превью] %ld штук по %ld КБ, %ld в секунду, на картинку "
              @"%ld мс (ожидание %ld, тело %ld, декодер %ld)%@",
              (long)YTLoadedCount,
              (long)(YTLoadedBytes / 1024 / YTBatchCount),
              perSecond,
              (long)(YTLoadedSeconds * 1000 / YTBatchCount),
              (long)(YTWaitSeconds * 1000 / YTBatchCount),
              (long)((YTNetSeconds - YTWaitSeconds) * 1000 / YTBatchCount),
              (long)((YTLoadedSeconds - YTNetSeconds) * 1000 / YTBatchCount),
              trust);
        YTBatchCount = 0;
        YTLoadedSeconds = 0;
        YTNetSeconds = 0;
        YTWaitSeconds = 0;
        YTLoadedBytes = 0;
    }
}
#pragma mark Загрузка
+ (UIImage *)fetch:(NSString *)url pixelWidth:(CGFloat)width {
    NSTimeInterval started = CFAbsoluteTimeGetCurrent();
    NSString *address = [self sized:url pixelWidth:width];
    UIImage *ready = [self frameFor:address width:width];
    if (ready != nil) {
        return ready;
    }
    NSMutableURLRequest *request =
        YTRequest(address, NSURLRequestUseProtocolCachePolicy, 20.0);
    YTHttpResponse *response = [YTHttp send:request bodyLimit:0];
    if (![response isSuccessful]) {
        if (![address isEqualToString:url]) {
            return [self fetch:url pixelWidth:width];
        }
        NSLog(@"[YouTube/Превью] Не забралось (%ld): %@",
              (long)response.statusCode, address);
        return nil;
    }
    NSTimeInterval downloaded = CFAbsoluteTimeGetCurrent();
    UIImage *image = [self decode:response.body pixelWidth:width];
    if (image == nil) {
        const uint8_t *head = [response.body bytes];
        NSLog(@"[YouTube/Превью] Не разобралось (%lu байт, %02X %02X %02X %02X): %@",
              (unsigned long)[response.body length],
              [response.body length] > 3 ? head[0] : 0,
              [response.body length] > 3 ? head[1] : 0,
              [response.body length] > 3 ? head[2] : 0,
              [response.body length] > 3 ? head[3] : 0,
              address);
        return nil;
    }
    [self recordStarted:started
                headers:response.headersAt
             downloaded:downloaded
                  bytes:[response.body length]];
    [self storeFrame:image for:address width:width];
    return image;
}
+ (NSMutableSet *)failures {
    static NSMutableSet *failures = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ failures = [[NSMutableSet alloc] init]; });
    return failures;
}
+ (BOOL)hasFailed:(NSString *)url {
    NSMutableSet *failures = [self failures];
    @synchronized (failures) {
        return [failures containsObject:url];
    }
}
+ (void)rememberFailure:(NSString *)url {
    NSMutableSet *failures = [self failures];
    @synchronized (failures) {
        if ([failures count] > 2000) {
            [failures removeAllObjects];
        }
        [failures addObject:url];
    }
}
+ (UIImage *)download:(NSString *)url pixelWidth:(CGFloat)width {
    UIImage *image = [self fetch:url pixelWidth:width];
    if (image == nil) {
        [self rememberFailure:url];
        return nil;
    }
    CGFloat have = CGImageGetWidth([image CGImage]);
    if (have < width) {
        @synchronized ([self exhausted]) {
            [[self exhausted] addObject:url];
        }
    }
    NSUInteger cost = (NSUInteger)(have * CGImageGetHeight([image CGImage]) *
                                   (YTSmallMemory() ? 2 : 4));
    [[self tally] noteObject:image cost:cost];
    [[self cache] setObject:image forKey:url cost:cost];
    return image;
}
#pragma mark Точки входа
+ (CGFloat)pixelWidthFor:(CGFloat)targetWidth {
    CGFloat scale = 1.0;
    if ([[UIScreen mainScreen] respondsToSelector:@selector(scale)]) {
        scale = [[UIScreen mainScreen] scale];
    }
    CGFloat asked = (targetWidth > 0) ? targetWidth : (CGFloat)120;
    CGFloat width = MIN(MAX(asked, (CGFloat)40), YTMaxDecodeWidth()) * scale;
    NSInteger chosen = [YTSettings thumbnailWidth];
    if (chosen > 0) {
        width = MIN(width, (CGFloat)chosen);
    }
    return width;
}
+ (void)loadInto:(UIView<YTImageTarget> *)view
             url:(NSString *)url
     targetWidth:(CGFloat)targetWidth {
    if (view == nil) {
        return;
    }
    objc_setAssociatedObject(view, (__bridge const void *)YTImageTag,
                             url, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if ([url length] == 0) {
        [view setImage:nil];
        return;
    }
    CGFloat width = [self pixelWidthFor:targetWidth];
    UIImage *ready = [self cachedFor:url pixelWidth:width];
    if (ready != nil) {
        [view setImage:ready];
        return;
    }
    [view setImage:nil];
    if ([self hasFailed:url]) {
        return;
    }
    __weak UIView<YTImageTarget> *weakView = view;
    [[self queue] push:^{
        @autoreleasepool {
            UIView<YTImageTarget> *target = weakView;
            if (target == nil) {
                return;
            }
            NSString *wanted = objc_getAssociatedObject(target,
                                                        (__bridge const void *)YTImageTag);
            if (![wanted isEqualToString:url]) {
                return;
            }
            UIImage *image = nil;
            @synchronized ([self lockFor:url]) {
                image = [self cachedFor:url pixelWidth:width];
                if (image == nil) {
                    image = [self download:url pixelWidth:width];
                }
            }
            if (image == nil) {
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                UIView<YTImageTarget> *late = weakView;
                NSString *still = objc_getAssociatedObject(late,
                                                           (__bridge const void *)YTImageTag);
                if ([still isEqualToString:url]) {
                    [late setImage:image];
                }
            });
        }
    }];
}
+ (void)loadUrl:(NSString *)url
    targetWidth:(CGFloat)targetWidth
     completion:(void (^)(UIImage *image))completion {
    if ([url length] == 0) {
        completion(nil);
        return;
    }
    CGFloat width = [self pixelWidthFor:targetWidth];
    UIImage *ready = [self cachedFor:url pixelWidth:width];
    if (ready != nil) {
        completion(ready);
        return;
    }
    [[self queue] push:^{
        @autoreleasepool {
            UIImage *image = nil;
            @synchronized ([self lockFor:url]) {
                image = [self cachedFor:url pixelWidth:width];
                if (image == nil) {
                    image = [self download:url pixelWidth:width];
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(image);
            });
        }
    }];
}
+ (void)dropCache {
    [[self cache] removeAllObjects];
    @synchronized ([self exhausted]) {
        [[self exhausted] removeAllObjects];
    }
}
+ (void)trim {
    [[self cache] removeAllObjects];
    NSMutableSet *failures = [self failures];
    @synchronized (failures) {
        [failures removeAllObjects];
    }
}
@end
