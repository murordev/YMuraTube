#import "YTHttp.h"
#import "YTStrings.h"
#import <Security/Security.h>
static NSString *const YTHttpErrorDomain = @"ru.ymuratube.app.http";
static const NSInteger YTHttpErrorBodyTooLarge = -4;
@implementation YTHttpResponse
- (BOOL)isSuccessful {
    return self.error == nil && self.statusCode >= 200 && self.statusCode < 300;
}
- (NSString *)text {
    if ([self.body length] == 0) {
        return @"";
    }
    NSString *value = [[NSString alloc] initWithData:self.body encoding:NSUTF8StringEncoding];
    return value ?: @"";
}
@end
static BOOL YTTrustIsValid(SecTrustRef trust, NSString *host);
static NSInteger YTTrustChecks = 0;
static NSTimeInterval YTTrustSeconds = 0;
Class YTNetworkClass(NSString *name) {
    return NSClassFromString(name);
}
NSMutableURLRequest *YTRequest(NSString *url,
                               NSURLRequestCachePolicy policy,
                               NSTimeInterval timeout) {
    NSURL *address = [NSURL URLWithString:url];
    if (address == nil) {
        NSLog(@"[YouTube/HTTP] Адрес не разобран: %@", url);
        return nil;
    }
    return [YTNetworkClass(@"NSMutableURLRequest") requestWithURL:address
                                                      cachePolicy:policy
                                                  timeoutInterval:timeout];
}
NSString *YTEncodeParameter(NSString *value) {
    if ([value length] == 0) {
        return @"";
    }
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(
        NULL,
        (__bridge CFStringRef)value,
        NULL,
        CFSTR(":/?#[]@!$&'()*+,;=%"),
        kCFStringEncodingUTF8);
    return (__bridge_transfer NSString *)escaped ?: @"";
}
static NSString *const YTServerTrustMethod = @"NSURLAuthenticationMethodServerTrust";
#pragma mark - Отдельный поток для соединений
@interface YTHttpThread : NSThread
@end
@implementation YTHttpThread
- (void)main {
    @autoreleasepool {
        NSRunLoop *loop = [NSRunLoop currentRunLoop];
        [loop addPort:[NSMachPort port] forMode:NSDefaultRunLoopMode];
        while (![self isCancelled]) {
            @autoreleasepool {
                [loop runMode:NSDefaultRunLoopMode
                   beforeDate:[NSDate dateWithTimeIntervalSinceNow:10.0]];
            }
        }
    }
}
@end
#pragma mark - Одно соединение
@interface YTHttpCall : NSObject <NSURLConnectionDataDelegate> {
    NSMutableData *_buffer;
    NSUInteger _limit;
    dispatch_semaphore_t _done;
    NSURLConnection *_connection;
    NSTimer *_watchdog;
    CFAbsoluteTime _lastActivity;
}
@property (nonatomic, strong) YTHttpResponse *result;
@property (nonatomic, assign) NSTimeInterval idleLimit;
@property (nonatomic, assign) BOOL caching;
@property (nonatomic, copy) void (^onHeaders)(YTHttpResponse *head);
@property (nonatomic, copy) BOOL (^onChunk)(NSData *chunk);
- (YTHttpResponse *)run:(NSURLRequest *)request
              bodyLimit:(NSUInteger)bodyLimit
               onThread:(NSThread *)thread;
@end
@implementation YTHttpCall
- (YTHttpResponse *)run:(NSURLRequest *)request
              bodyLimit:(NSUInteger)bodyLimit
               onThread:(NSThread *)thread {
    _buffer = [NSMutableData data];
    _limit = bodyLimit;
    _done = dispatch_semaphore_create(0);
    self.result = [[YTHttpResponse alloc] init];
    self.result.expectedLength = -1;
    _connection = [[YTNetworkClass(@"NSURLConnection") alloc] initWithRequest:request
                                                                     delegate:self
                                                             startImmediately:NO];
    [self performSelector:@selector(startOnThread)
                 onThread:thread
               withObject:nil
            waitUntilDone:NO];
    dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(90.0 * NSEC_PER_SEC));
    if (dispatch_semaphore_wait(_done, deadline) != 0) {
        [self performSelector:@selector(cancelOnThread)
                     onThread:thread
                   withObject:nil
                waitUntilDone:NO];
        self.result.error = [NSError errorWithDomain:YTHttpErrorDomain
                                                code:NSURLErrorTimedOut
                                            userInfo:[NSDictionary dictionaryWithObject:YTLoc(@"Сервер не ответил")
                                                                                 forKey:NSLocalizedDescriptionKey]];
    }
    return self.result;
}
- (void)startOnThread {
    [_connection scheduleInRunLoop:[NSRunLoop currentRunLoop]
                           forMode:NSDefaultRunLoopMode];
    [_connection start];
    if (self.idleLimit > 0) {
        _lastActivity = CFAbsoluteTimeGetCurrent();
        _watchdog = [NSTimer timerWithTimeInterval:1.0
                                            target:self
                                          selector:@selector(checkIdle:)
                                          userInfo:nil
                                           repeats:YES];
        [[NSRunLoop currentRunLoop] addTimer:_watchdog forMode:NSDefaultRunLoopMode];
    }
}
- (void)checkIdle:(NSTimer *)timer {
    if (CFAbsoluteTimeGetCurrent() - _lastActivity < self.idleLimit) {
        return;
    }
    [_connection cancel];
    if (self.result.error == nil) {
        self.result.error = [NSError errorWithDomain:YTHttpErrorDomain
                                                code:NSURLErrorTimedOut
                                            userInfo:[NSDictionary dictionaryWithObject:YTLoc(@"Сервер не ответил")
                                                                                 forKey:NSLocalizedDescriptionKey]];
    }
    NSLog(@"[YouTube/HTTP] Сервер молчит %.0f с — обрываем: %@",
          self.idleLimit, [[[_connection originalRequest] URL] host]);
    [self finish];
}
- (void)cancelOnThread {
    [_watchdog invalidate];
    _watchdog = nil;
    [_connection cancel];
}
- (void)finish {
    [_watchdog invalidate];
    _watchdog = nil;
    dispatch_semaphore_signal(_done);
}
#pragma mark Данные
- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response {
    [_buffer setLength:0];
    _lastActivity = CFAbsoluteTimeGetCurrent();
    self.result.headersAt = CFAbsoluteTimeGetCurrent();
    self.result.expectedLength = [response expectedContentLength];
    if ([response isKindOfClass:YTNetworkClass(@"NSHTTPURLResponse")]) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        self.result.statusCode = [http statusCode];
        self.result.headers = [http allHeaderFields];
    }
    if (self.onHeaders != nil) {
        self.onHeaders(self.result);
    }
}
- (NSCachedURLResponse *)connection:(NSURLConnection *)connection
                  willCacheResponse:(NSCachedURLResponse *)cached {
    return self.caching ? cached : nil;
}
- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
    _lastActivity = CFAbsoluteTimeGetCurrent();
    if (self.onChunk != nil) {
        if (!self.onChunk(data)) {
            [connection cancel];
            [self finish];
        }
        return;
    }
    [_buffer appendData:data];
    if (_limit > 0 && [_buffer length] > _limit) {
        [connection cancel];
        NSString *text = [NSString stringWithFormat:@"Ответ больше %lu МБ",
                                                    (unsigned long)(_limit / 1024 / 1024)];
        self.result.error = [NSError errorWithDomain:YTHttpErrorDomain
                                                code:YTHttpErrorBodyTooLarge
                                            userInfo:[NSDictionary dictionaryWithObject:text
                                                                                 forKey:NSLocalizedDescriptionKey]];
        [_buffer setLength:0];
        [self finish];
    }
}
- (void)connectionDidFinishLoading:(NSURLConnection *)connection {
    self.result.body = [NSData dataWithData:_buffer];
    [self finish];
}
- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error {
    if (self.result.error == nil) {
        self.result.error = error;
    }
    [self finish];
}
#pragma mark Сертификаты
- (void)connection:(NSURLConnection *)connection
        willSendRequestForAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge {
    NSURLProtectionSpace *space = [challenge protectionSpace];
    if (![[space authenticationMethod] isEqualToString:YTServerTrustMethod]) {
        [[challenge sender] continueWithoutCredentialForAuthenticationChallenge:challenge];
        return;
    }
    SecTrustRef trust = [space serverTrust];
#ifdef YT_INSECURE_TLS
    NSLog(@"[YouTube/TLS] !!! ПРОВЕРКА СЕРТИФИКАТОВ ОТКЛЮЧЕНА (отладочная "
          @"сборка), доверяем кому угодно: %@", [space host]);
    if (trust != NULL) {
        NSURLCredential *credential =
            [YTNetworkClass(@"NSURLCredential") credentialForTrust:trust];
        [[challenge sender] useCredential:credential forAuthenticationChallenge:challenge];
        return;
    }
#endif
    NSTimeInterval checkedAt = CFAbsoluteTimeGetCurrent();
    if (trust != NULL && YTTrustIsValid(trust, [space host])) {
        @synchronized ([YTHttp class]) {
            YTTrustChecks++;
            YTTrustSeconds += CFAbsoluteTimeGetCurrent() - checkedAt;
        }
        NSURLCredential *credential =
            [YTNetworkClass(@"NSURLCredential") credentialForTrust:trust];
        [[challenge sender] useCredential:credential forAuthenticationChallenge:challenge];
        return;
    }
    NSLog(@"[YouTube/TLS] Цепочка отвергнута: %@", [space host]);
    [[challenge sender] cancelAuthenticationChallenge:challenge];
}
@end
#pragma mark - Проверка цепочки
static BOOL YTTrustResultIsOk(SecTrustResultType result) {
    return result == kSecTrustResultUnspecified || result == kSecTrustResultProceed;
}
static NSArray *YTBundledAnchors(void) {
    static NSArray *anchors = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *paths = [[NSBundle mainBundle] pathsForResourcesOfType:@"der"
                                                            inDirectory:@"certs"];
        NSMutableArray *loaded = [NSMutableArray array];
        for (NSString *path in [paths sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *name = [[path lastPathComponent] stringByDeletingPathExtension];
            NSData *data = [NSData dataWithContentsOfFile:path];
            if ([data length] == 0) {
                NSLog(@"[YouTube/TLS] Корень %@ не прочитан", name);
                continue;
            }
            SecCertificateRef certificate =
                SecCertificateCreateWithData(NULL, (__bridge CFDataRef)data);
            if (certificate != NULL) {
                [loaded addObject:(__bridge_transfer id)certificate];
            } else {
                NSLog(@"[YouTube/TLS] Корень %@ не разобран", name);
            }
        }
        NSLog(@"[YouTube/TLS] Вшитых корней: %lu", (unsigned long)[loaded count]);
        for (id certificate in loaded) {
            CFStringRef summary =
                SecCertificateCopySubjectSummary((__bridge SecCertificateRef)certificate);
            NSLog(@"[YouTube/TLS]   корень: %@",
                  (__bridge NSString *)summary ?: @"без имени");
            if (summary != NULL) {
                CFRelease(summary);
            }
        }
        anchors = [loaded copy];
    });
    return anchors;
}
__attribute__((unused))
static NSString *YTTrustResultName(SecTrustResultType result) {
    switch (result) {
        case kSecTrustResultInvalid:                 return @"Invalid";
        case kSecTrustResultProceed:                 return @"Proceed";
        case kSecTrustResultDeny:                    return @"Deny";
        case kSecTrustResultUnspecified:             return @"Unspecified";
        case kSecTrustResultRecoverableTrustFailure: return @"RecoverableTrustFailure";
        case kSecTrustResultFatalTrustFailure:       return @"FatalTrustFailure";
        case kSecTrustResultOtherError:              return @"OtherError";
        default:                                     return @"?";
    }
}
static NSArray *YTChainOf(SecTrustRef trust) {
    NSMutableArray *chain = [NSMutableArray array];
    CFIndex count = SecTrustGetCertificateCount(trust);
    for (CFIndex i = 0; i < count; i++) {
        SecCertificateRef certificate = SecTrustGetCertificateAtIndex(trust, i);
        if (certificate != NULL) {
            [chain addObject:(__bridge id)certificate];
        }
    }
    return chain;
}
static void YTLogChain(NSArray *chain) {
    NSLog(@"[YouTube/TLS] Прислано звеньев: %lu", (unsigned long)[chain count]);
    for (NSUInteger i = 0; i < [chain count]; i++) {
        SecCertificateRef certificate = (__bridge SecCertificateRef)[chain objectAtIndex:i];
        CFStringRef summary = SecCertificateCopySubjectSummary(certificate);
        NSLog(@"[YouTube/TLS]   %lu: %@", (unsigned long)i,
              (__bridge NSString *)summary ?: @"без имени");
        if (summary != NULL) {
            CFRelease(summary);
        }
    }
}
static BOOL YTEvaluateWithAnchors(NSArray *chain, NSString *host,
                                  NSArray *anchors, BOOL anchorsOnly) {
    SecPolicyRef policy = SecPolicyCreateSSL(true, (__bridge CFStringRef)host);
    if (policy == NULL) {
        return NO;
    }
    SecTrustRef trust = NULL;
    OSStatus status = SecTrustCreateWithCertificates((__bridge CFArrayRef)chain,
                                                     policy, &trust);
    CFRelease(policy);
    if (status != errSecSuccess || trust == NULL) {
        NSLog(@"[YouTube/TLS] Объект доверия не создан: %ld", (long)status);
        return NO;
    }
    SecTrustSetAnchorCertificates(trust, (__bridge CFArrayRef)anchors);
    SecTrustSetAnchorCertificatesOnly(trust, anchorsOnly);
    SecTrustResultType result = kSecTrustResultInvalid;
    status = SecTrustEvaluate(trust, &result);
    NSLog(@"[YouTube/TLS] Со своими корнями (%@): %@ (код %ld)",
          anchorsOnly ? @"только они" : @"вместе с системными",
          YTTrustResultName(result), (long)status);
    CFRelease(trust);
    return status == errSecSuccess && YTTrustResultIsOk(result);
}
static BOOL YTTrustIsValid(SecTrustRef trust, NSString *host) {
    SecTrustResultType result = kSecTrustResultInvalid;
    OSStatus status = SecTrustEvaluate(trust, &result);
    if (status == errSecSuccess && YTTrustResultIsOk(result)) {
        return YES;
    }
    NSLog(@"[YouTube/TLS] %@: система отвергла — %@ (код %ld), часы устройства %@",
          host, YTTrustResultName(result), (long)status, [NSDate date]);
    NSArray *chain = YTChainOf(trust);
    YTLogChain(chain);
    NSArray *anchors = YTBundledAnchors();
    if ([anchors count] == 0 || [chain count] == 0) {
        return NO;
    }
    if (YTEvaluateWithAnchors(chain, host, anchors, NO)) {
        return YES;
    }
    if (YTEvaluateWithAnchors(chain, host, anchors, YES)) {
        return YES;
    }
    NSMutableSet *anchorNames = [NSMutableSet set];
    for (id certificate in anchors) {
        CFStringRef summary =
            SecCertificateCopySubjectSummary((__bridge SecCertificateRef)certificate);
        if (summary != NULL) {
            [anchorNames addObject:(__bridge NSString *)summary];
            CFRelease(summary);
        }
    }
    NSMutableArray *trimmed = [NSMutableArray array];
    for (id certificate in chain) {
        CFStringRef summary =
            SecCertificateCopySubjectSummary((__bridge SecCertificateRef)certificate);
        NSString *name = (__bridge NSString *)summary;
        BOOL isAnchor = (name != nil && [anchorNames containsObject:name]);
        if (summary != NULL) {
            CFRelease(summary);
        }
        if (!isAnchor) {
            [trimmed addObject:certificate];
        }
    }
    if ([trimmed count] == 0 || [trimmed count] == [chain count]) {
        return NO;
    }
    NSLog(@"[YouTube/TLS] Пробуем без присланных корней: осталось %lu звеньев",
          (unsigned long)[trimmed count]);
    return YTEvaluateWithAnchors(trimmed, host, anchors, YES);
}
#pragma mark - Клиент
@interface YTCacheEntry : NSObject
@property (nonatomic, strong) YTHttpResponse *response;
@property (nonatomic, assign) NSTimeInterval storedAt;
@end
@implementation YTCacheEntry
@end
@implementation YTHttp
+ (NSThread *)thread {
    static YTHttpThread *thread = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        thread = [[YTHttpThread alloc] init];
        [thread setName:@"ru.ymuratube.app.http"];
        [thread start];
    });
    return thread;
}
+ (void)initialize {
    if (self != [YTHttp class]) {
        return;
    }
    Class cacheClass = YTNetworkClass(@"NSURLCache");
    id cache = [[cacheClass alloc] initWithMemoryCapacity:2 * 1024 * 1024
                                             diskCapacity:48 * 1024 * 1024
                                                 diskPath:@"youtube-http"];
    [cacheClass setSharedURLCache:cache];
}
+ (NSInteger)trustChecks {
    @synchronized (self) {
        return YTTrustChecks;
    }
}
+ (NSTimeInterval)trustSeconds {
    @synchronized (self) {
        return YTTrustSeconds;
    }
}
+ (NSMutableDictionary *)memoryCache {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSMutableDictionary alloc] init];
    });
    return cache;
}
+ (YTHttpResponse *)send:(NSURLRequest *)request bodyLimit:(NSUInteger)bodyLimit {
    return [self send:request bodyLimit:bodyLimit caching:YES];
}
+ (YTHttpResponse *)send:(NSURLRequest *)request
               bodyLimit:(NSUInteger)bodyLimit
                 caching:(BOOL)caching {
    if (request == nil) {
        YTHttpResponse *failed = [[YTHttpResponse alloc] init];
        failed.error = [NSError errorWithDomain:YTHttpErrorDomain
                                           code:NSURLErrorBadURL
                                       userInfo:nil];
        return failed;
    }
    if ([NSThread isMainThread]) {
        NSLog(@"[YouTube/HTTP] Запрос с главного потока: %@", [[request URL] absoluteString]);
    }
    YTHttpCall *call = [[YTHttpCall alloc] init];
    [call setCaching:caching];
    YTHttpResponse *response = [call run:request bodyLimit:bodyLimit onThread:[self thread]];
    return response;
}
+ (YTHttpResponse *)stream:(NSURLRequest *)request
                 onHeaders:(void (^)(YTHttpResponse *head))onHeaders
                   onChunk:(BOOL (^)(NSData *chunk))onChunk {
    return [self stream:request idleLimit:0 onHeaders:onHeaders onChunk:onChunk];
}
+ (YTHttpResponse *)stream:(NSURLRequest *)request
                 idleLimit:(NSTimeInterval)idleLimit
                 onHeaders:(void (^)(YTHttpResponse *head))onHeaders
                   onChunk:(BOOL (^)(NSData *chunk))onChunk {
    YTHttpCall *call = [[YTHttpCall alloc] init];
    [call setCaching:NO];
    [call setIdleLimit:idleLimit];
    [call setOnHeaders:onHeaders];
    [call setOnChunk:onChunk];
    YTHttpResponse *response = [call run:request bodyLimit:0 onThread:[self thread]];
    return response;
}
+ (YTHttpResponse *)send:(NSURLRequest *)request
               bodyLimit:(NSUInteger)bodyLimit
             cacheForTTL:(NSTimeInterval)ttl {
    if (ttl <= 0) {
        return [self send:request bodyLimit:bodyLimit];
    }
    NSData *body = [request HTTPBody];
    NSString *key = [NSString stringWithFormat:@"%@|%lu|%lu",
                     [[request URL] absoluteString],
                     (unsigned long)[body length],
                     (unsigned long)[body hash]];
    NSMutableDictionary *cache = [self memoryCache];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    @synchronized (cache) {
        YTCacheEntry *entry = [cache objectForKey:key];
        if (entry != nil && now - entry.storedAt < ttl) {
            return entry.response;
        }
    }
    @synchronized ([self lockForKey:key]) {
        @synchronized (cache) {
            YTCacheEntry *entry = [cache objectForKey:key];
            if (entry != nil
                && [NSDate timeIntervalSinceReferenceDate] - entry.storedAt < ttl) {
                return entry.response;
            }
        }
        return [self fetchAndStore:request bodyLimit:bodyLimit key:key ttl:ttl];
    }
}
+ (id)lockForKey:(NSString *)key {
    static NSMutableDictionary *locks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ locks = [[NSMutableDictionary alloc] init]; });
    @synchronized (locks) {
        id lock = [locks objectForKey:key];
        if (lock == nil) {
            lock = [[NSObject alloc] init];
            if ([locks count] > 64) {
                [locks removeAllObjects];
            }
            [locks setObject:lock forKey:key];
        }
        return lock;
    }
}
+ (YTHttpResponse *)fetchAndStore:(NSURLRequest *)request
                        bodyLimit:(NSUInteger)bodyLimit
                              key:(NSString *)key
                              ttl:(NSTimeInterval)ttl {
    NSMutableDictionary *cache = [self memoryCache];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    YTHttpResponse *response = [self send:request bodyLimit:bodyLimit];
    if ([response isSuccessful]) {
        YTCacheEntry *entry = [[YTCacheEntry alloc] init];
        entry.response = response;
        entry.storedAt = now;
        @synchronized (cache) {
            if ([cache count] > 32) {
                [cache removeAllObjects];
            }
            [cache setObject:entry forKey:key];
        }
    }
    return response;
}
+ (void)dropMemoryCache {
    NSMutableDictionary *cache = [self memoryCache];
    @synchronized (cache) {
        [cache removeAllObjects];
    }
}
@end
BOOL YTServerTrustIsValid(SecTrustRef trust, NSString *host) {
    return YTTrustIsValid(trust, host);
}
