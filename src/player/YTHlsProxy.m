#import "YTHlsProxy.h"
#import "YTApi.h"
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>
#import <errno.h>
#import <string.h>
#import <dlfcn.h>
#import "YTHttp.h"
#import "YTMp4.h"
#import "YTSabr.h"
#import "YTStreams.h"
#import "YTTsMuxer.h"
#import "YTUtil.h"
#import "YTMemoryCensus.h"
@interface YTPendingSample : NSObject
@property (nonatomic, strong) NSData *data;
@property (nonatomic, assign) uint64_t pts;
@property (nonatomic, assign) uint64_t dts;
@property (nonatomic, assign) BOOL isVideo;
@property (nonatomic, assign) BOOL keyframe;
@property (nonatomic, assign) double seconds;
@property (nonatomic, assign) uint32_t scale;
@end
@implementation YTPendingSample
@end
@interface YTSegmentPlan : NSObject
@property (nonatomic, assign) double start;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) BOOL isLast;
@property (nonatomic, strong) YTSidxEntry *videoFragment;
@property (nonatomic, strong) NSArray *audioFragments;
@end
@implementation YTSegmentPlan
@end
@implementation YTHlsProxy {
    int _socket;
    uint16_t _port;
    NSThread *_thread;
    YTFormat *_video;
    YTFormat *_audio;
    NSDictionary *(^_urlRefresher)(void);
    NSTimeInterval _refreshedAt;
    NSString *_staleVideoUrl;
    NSString *_staleAudioUrl;
    YTTrackInit *_videoInit;
    YTTrackInit *_audioInit;
    NSArray *_segments;
    NSString *_playlist;
    NSTimeInterval _duration;
    NSUInteger _session;
    NSString *_relay;
    BOOL _explained;
    BOOL _refusedByAddress;
    NSUInteger _playerRequests;
    YTSabr *_sabr;
    YTTrackInit *_sabrVideoInit;
    YTTrackInit *_sabrAudioInit;
    NSInteger _sabrVideoInitItag;
    NSTimeInterval _sabrStep;
    NSInteger _sabrCount;
    NSArray *_sabrStarts;
    NSArray *_sabrSpans;
    NSMutableDictionary *_shownItags;
    NSInteger _shownItag;
    NSMutableDictionary *_sabrInits;
    long long _relayTotal;
    NSTimeInterval _relayDuration;
    NSUInteger _relayTicket;
    NSData *_lastSegment;
    NSInteger _lastSegmentIndex;
    NSObject *_lock;
    BOOL _sabrLive;
    NSMutableDictionary *_liveTimeline;
    NSTimeInterval _liveClock;
    NSMutableArray *_liveLines;
    NSInteger _liveFirst;
    NSInteger _liveLast;
    NSTimeInterval _liveLongest;
    NSInteger _liveServed;
    BOOL _liveGot;
    NSTimeInterval _liveFedAt;
    BOOL _liveEnded;
    NSInteger _liveEmpties;
    NSTimeInterval _liveRestartAt;
    NSTimeInterval _liveStartWaitAt;
    NSTimeInterval _liveGapAt;
    NSInteger _liveGapAfter;
    NSTimeInterval _liveFilledEver;
    NSTimeInterval _liveRateWall;
    NSTimeInterval _liveRateMedia;
    NSInteger _liveLagRuns;
    NSTimeInterval _liveLagAt;
    NSTimeInterval _liveLagFilled;
}
+ (YTHlsProxy *)shared {
    static YTHlsProxy *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[YTHlsProxy alloc] init]; });
    return shared;
}
- (id)init {
    self = [super init];
    if (self != nil) {
        _socket = -1;
        _lock = [[NSObject alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(memoryCensus:)
                                                     name:YTMemoryCensusNotification
                                                   object:nil];
    }
    return self;
}
- (void)memoryCensus:(NSNotification *)note {
    YTSabr *sabr = nil;
    NSString *segment = nil;
    @synchronized (_lock) {
        sabr = _sabr;
        segment = (_lastSegment != nil)
            ? [NSString stringWithFormat:@", собранный кусок %lu КБ",
               (unsigned long)([_lastSegment length] / 1024)] : @"";
    }
    if (sabr == nil) {
        return;
    }
    [[[note userInfo] objectForKey:YTMemoryCensusNotesKey] addObject:
        [NSString stringWithFormat:@"подача: %@%@", [sabr storageNote], segment]];
}
#pragma mark Сервер
- (BOOL)ensureListening {
    @synchronized (_lock) {
        return [self openPort];
    }
}
- (BOOL)reviveListenerKeepingPort {
    @synchronized (_lock) {
        if (_socket >= 0 && [self stillListening]) {
            return YES;
        }
        uint16_t was = _port;
        if (![self openPort]) {
            return NO;
        }
        BOOL same = (_port == was);
        NSLog(@"[YouTube/Прокси] Слушатель поднят после сна, порт %@",
              same ? @"прежний — играем дальше"
                   : @"новый — придётся пересобрать");
        return same;
    }
}
- (BOOL)openPort {
    if (_socket >= 0 && [self stillListening]) {
        return YES;
    }
    uint16_t previous = 0;
    if (_socket >= 0) {
        int listening = 0;
        socklen_t size = sizeof(listening);
        NSString *why = (getsockopt(_socket, SOL_SOCKET, SO_ACCEPTCONN, &listening, &size) != 0)
            ? [NSString stringWithFormat:@"описатель %d: %s", _socket, strerror(errno)]
            : [NSString stringWithFormat:@"описатель %d занят не слушающим сокетом", _socket];
        NSLog(@"[YouTube/Прокси] Порт %u больше не слушает (%@) — поднимаем заново",
              _port, why);
        previous = _port;
        close(_socket);
        _socket = -1;
        _port = 0;
    }
    _socket = socket(AF_INET, SOCK_STREAM, 0);
    if (_socket < 0) {
        NSLog(@"[YouTube/Прокси] Сокет не создан");
        return NO;
    }
    int val = 1;
    setsockopt(_socket, SOL_SOCKET, 0x1022 , &val, sizeof(val));
    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = htons(previous);
    BOOL bound = (bind(_socket, (struct sockaddr *)&address, sizeof(address)) == 0);
    if (!bound && previous != 0) {
        NSLog(@"[YouTube/Прокси] Прежний порт %u не отдали — берём любой", previous);
        address.sin_port = 0;
        bound = (bind(_socket, (struct sockaddr *)&address, sizeof(address)) == 0);
    }
    if (!bound || listen(_socket, 8) < 0) {
        NSLog(@"[YouTube/Прокси] Не удалось занять порт");
        close(_socket);
        _socket = -1;
        return NO;
    }
    socklen_t size = sizeof(address);
    if (getsockname(_socket, (struct sockaddr *)&address, &size) == 0) {
        _port = ntohs(address.sin_port);
    }
    NSLog(@"[YouTube/Прокси] Слушаем 127.0.0.1:%u", _port);
    static BOOL proxyNoted = NO;
    if (!proxyNoted) {
        proxyNoted = YES;
        NSLog(@"[YouTube/Прокси] Прокси системы: %@", [self systemProxyNote]);
    }
    _thread = [[NSThread alloc] initWithTarget:self
                                      selector:@selector(acceptLoop:)
                                        object:[NSNumber numberWithInt:_socket]];
    [_thread setName:@"ru.ymuratube.app.proxy"];
    [_thread start];
    return YES;
}
- (BOOL)stillListening {
    int listening = 0;
    socklen_t size = sizeof(listening);
    if (getsockopt(_socket, SOL_SOCKET, SO_ACCEPTCONN, &listening, &size) == 0) {
        return listening != 0;
    }
    if (errno != ENOPROTOOPT) {
        return NO;
    }
    int type = 0;
    socklen_t typeSize = sizeof(type);
    if (getsockopt(_socket, SOL_SOCKET, SO_TYPE, &type, &typeSize) != 0 || type != SOCK_STREAM) {
        return NO;
    }
    struct sockaddr_in address;
    socklen_t addressSize = sizeof(address);
    memset(&address, 0, sizeof(address));
    if (getsockname(_socket, (struct sockaddr *)&address, &addressSize) != 0) {
        return NO;
    }
    return address.sin_family == AF_INET && ntohs(address.sin_port) == _port;
}
- (void)acceptLoop:(NSNumber *)handle {
    int listener = [handle intValue];
    while (YES) {
        @autoreleasepool {
            int client = accept(listener, NULL, NULL);
            if (client < 0) {
                int failure = errno;
                if (failure != EINTR && failure != ECONNABORTED) {
                    NSLog(@"[YouTube/Прокси] Соединение не принято: %s", strerror(failure));
                }
                if (failure == EBADF || failure == EINVAL || failure == ENOTSOCK) {
                    @synchronized (self) {
                        if (_socket == listener) {
                            close(_socket);
                            _socket = -1;
                        }
                        [self openPort];
                        if (_socket > 0 && _socket != listener) {
                            _thread = [[NSThread alloc] initWithTarget:self
                                                              selector:@selector(acceptLoop:)
                                                                object:[NSNumber numberWithInt:_socket]];
                            [_thread setName:@"ru.ymuratube.app.proxy"];
                            [_thread start];
                            return;
                        }
                    }
                }
                usleep(200 * 1000);
                continue;
            }
            int yes = 1;
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
            struct timeval timeout;
            timeout.tv_sec = 20;
            timeout.tv_usec = 0;
            setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
            setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
            [NSThread detachNewThreadSelector:@selector(serveClient:)
                                     toTarget:self
                                   withObject:[NSNumber numberWithInt:client]];
        }
    }
}
- (void)serveClient:(NSNumber *)handle {
    @autoreleasepool {
        int client = [handle intValue];
        if (client == _socket) {
            NSLog(@"[YouTube/Прокси] Описатель %d — он же слушающий; "
                  @"соединение не обслуживаем", client);
            return;
        }
        char buffer[2048];
        ssize_t read = recv(client, buffer, sizeof(buffer) - 1, 0);
        if (read <= 0) {
            close(client);
            return;
        }
        buffer[read] = '\0';
        NSString *request = [NSString stringWithUTF8String:buffer];
        NSString *path = [self pathFromRequest:request];
        if (path == nil) {
            [self send:client status:@"400 Bad Request" type:@"text/plain" body:nil];
            close(client);
            return;
        }
        [self handlePath:path client:client request:request];
        close(client);
    }
}
- (NSString *)pathFromRequest:(NSString *)request {
    if ([request length] == 0) {
        return nil;
    }
    NSArray *parts = [request componentsSeparatedByString:@" "];
    if ([parts count] < 2) {
        return nil;
    }
    return [parts objectAtIndex:1];
}
- (void)send:(int)client status:(NSString *)status type:(NSString *)type body:(NSData *)body {
    [self send:client status:status type:type body:body
        ranged:NO start:0 total:(long long)[body length]];
}
- (void)send:(int)client
      status:(NSString *)status
        type:(NSString *)type
        body:(NSData *)body
      ranged:(BOOL)ranged
       start:(long long)start
       total:(long long)total {
    NSMutableString *extra = [NSMutableString string];
    [extra appendString:@"Accept-Ranges: bytes\r\n"];
    if (ranged) {
        [extra appendFormat:@"Content-Range: bytes %lld-%lld/%lld\r\n",
            start, start + (long long)[body length] - 1, total];
    }
    NSString *head = [NSString stringWithFormat:
        @"HTTP/1.1 %@\r\n"
        @"Content-Type: %@\r\n"
        @"Content-Length: %lu\r\n"
        @"%@"
        @"Connection: close\r\n"
        @"\r\n",
        status, type, (unsigned long)[body length], extra];
    NSData *headData = [head dataUsingEncoding:NSUTF8StringEncoding];
    if (![self writeAll:client data:headData]) {
        return;
    }
    if ([body length] > 0) {
        [self writeAll:client data:body];
    }
}
- (BOOL)writeAll:(int)client data:(NSData *)data {
    const uint8_t *bytes = [data bytes];
    NSUInteger remaining = [data length];
    while (remaining > 0) {
        ssize_t written = send(client, bytes, remaining, 0);
        if (written <= 0) {
            return NO;
        }
        bytes += written;
        remaining -= (NSUInteger)written;
    }
    return YES;
}
#pragma mark Разбор запроса
- (BOOL)parseRange:(NSString *)request start:(long long *)start end:(long long *)end {
    NSRange marker = [request rangeOfString:@"Range: bytes="
                                    options:NSCaseInsensitiveSearch];
    if (marker.location == NSNotFound) {
        return NO;
    }
    NSString *tail = [request substringFromIndex:marker.location + marker.length];
    NSRange line = [tail rangeOfString:@"\r\n"];
    if (line.location != NSNotFound) {
        tail = [tail substringToIndex:line.location];
    }
    NSArray *parts = [tail componentsSeparatedByString:@"-"];
    if ([parts count] == 0) {
        return NO;
    }
    *start = [[parts objectAtIndex:0] longLongValue];
    *end = ([parts count] > 1 && [[parts objectAtIndex:1] length] > 0)
        ? [[parts objectAtIndex:1] longLongValue]
        : -1;
    return YES;
}
- (void)sendSegment:(NSData *)segment client:(int)client request:(NSString *)request {
    long long start = 0;
    long long end = -1;
    if (![self parseRange:request start:&start end:&end]) {
        [self send:client
            status:@"200 OK"
              type:@"video/mp2t"
              body:segment
            ranged:NO
             start:0
             total:[segment length]];
        return;
    }
    long long total = (long long)[segment length];
    if (start < 0 || start >= total) {
        [self send:client status:@"416 Requested Range Not Satisfiable"
              type:@"text/plain" body:nil ranged:NO start:0 total:total];
        return;
    }
    if (end < 0 || end >= total) {
        end = total - 1;
    }
    NSData *slice = [segment subdataWithRange:
        NSMakeRange((NSUInteger)start, (NSUInteger)(end - start + 1))];
    [self send:client
        status:@"206 Partial Content"
          type:@"video/mp2t"
          body:slice
        ranged:YES
         start:start
         total:total];
}
- (void)handlePath:(NSString *)path client:(int)client request:(NSString *)request {
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    if ([parts count] < 3) {
        NSLog(@"[YouTube/Прокси] Непонятный путь: %@ — 404", path);
        [self send:client status:@"404 Not Found" type:@"text/plain" body:nil];
        return;
    }
    NSUInteger session = (NSUInteger)[[parts objectAtIndex:1] integerValue];
    NSString *playlist = nil;
    NSArray *segments = nil;
    YTFormat *video = nil;
    YTFormat *audio = nil;
    YTTrackInit *videoInit = nil;
    YTTrackInit *audioInit = nil;
    @synchronized (_lock) {
        if (session != _session) {
            NSLog(@"[YouTube/Прокси] Запрос прежнего потока %lu (нынешний %lu): %@ — 410",
                  (unsigned long)session, (unsigned long)_session, path);
            [self send:client status:@"410 Gone" type:@"text/plain" body:nil];
            return;
        }
        _playerRequests++;
        playlist = _playlist;
        segments = _segments;
        video = _video;
        audio = _audio;
        videoInit = _videoInit;
        audioInit = _audioInit;
    }
    NSString *tail = [parts objectAtIndex:2];
    if ([tail isEqualToString:@"r.mp4"]) {
        [self relay:client request:request];
        return;
    }
    if ([tail isEqualToString:@"p.m3u8"]) {
        NSLog(@"[YouTube/Прокси] Запрошен плейлист");
        if (_sabrLive && _sabr != nil) {
            NSString *fresh = [self livePlaylistFor:_sabr];
            if ([fresh length] > 0) {
                playlist = fresh;
                @synchronized (_lock) {
                    _playlist = fresh;
                }
            }
        }
        [self send:client
            status:@"200 OK"
              type:@"application/vnd.apple.mpegurl"
              body:[playlist dataUsingEncoding:NSUTF8StringEncoding]];
        return;
    }
    if ([parts count] >= 4 && [tail isEqualToString:@"s"]) {
        NSInteger index = [[[parts objectAtIndex:3] stringByDeletingPathExtension] integerValue];
        if (index < 0 || (_sabr == nil && index >= (NSInteger)[segments count])) {
            [self send:client status:@"404 Not Found" type:@"text/plain" body:nil];
            return;
        }
        NSTimeInterval started = CFAbsoluteTimeGetCurrent();
        NSData *segment = nil;
        BOOL cached = NO;
        @synchronized (_lock) {
            if (_lastSegment != nil && _lastSegmentIndex == index) {
                segment = _lastSegment;
                cached = YES;
            }
        }
        if (segment == nil && _sabr != nil) {
            segment = [self buildSabrSegment:index];
        }
        if (segment == nil && [segments count] > 0) {
            segment = [self buildSegment:[segments objectAtIndex:index]
                                   index:index
                                   video:video
                                   audio:audio
                               videoInit:videoInit
                               audioInit:audioInit];
            if (segment != nil) {
                @synchronized (_lock) {
                    _lastSegment = segment;
                    _lastSegmentIndex = index;
                }
            }
        }
        if (segment == nil) {
            [self send:client status:@"500 Internal Server Error" type:@"text/plain" body:nil];
            return;
        }
        NSLog(@"[YouTube/Прокси] Сегмент %ld: %lu КБ за %ld мс%@",
              (long)index, (unsigned long)([segment length] / 1024),
              (long)((CFAbsoluteTimeGetCurrent() - started) * 1000),
              cached ? @" (из памяти)" : @"");
        @synchronized (_lock) {
            if (_sabrLive && index + 1 > _liveServed) {
                _liveServed = index + 1;
            }
        }
        [self sendSegment:segment client:client request:request];
        return;
    }
    [self send:client status:@"404 Not Found" type:@"text/plain" body:nil];
}
- (void)relay:(int)client request:(NSString *)request {
    NSString *remote = nil;
    @synchronized (_lock) {
        remote = _relay;
    }
    NSUInteger mine = 0;
    @synchronized (_lock) {
        if ([_relay length] == 0) {
            remote = nil;
        }
        _relayTicket++;
        mine = _relayTicket;
    }
    if ([remote length] == 0) {
        [self send:client status:@"404 Not Found" type:@"text/plain" body:nil];
        return;
    }
    long long start = 0;
    long long end = -1;
    [self parseRange:request start:&start end:&end];
    if (start < 0) {
        start = 0;
    }
    const long long step = 1024 * 1024;
    NSData *first = [self relayFetch:remote from:start to:start + step - 1];
    if (![self relayIsCurrent:mine]) {
        return;
    }
    if ([first length] == 0) {
        [self send:client status:@"502 Bad Gateway" type:@"text/plain" body:nil];
        return;
    }
    long long total = _relayTotal;
    if (total <= 0) {
        total = start + (long long)[first length];
    }
    if (end < start || end >= total) {
        end = total - 1;
    }
    long long length = end - start + 1;
    NSString *head = [NSString stringWithFormat:
        @"HTTP/1.1 206 Partial Content\r\n"
        @"Content-Type: video/mp4\r\n"
        @"Content-Length: %lld\r\n"
        @"Content-Range: bytes %lld-%lld/%lld\r\n"
        @"Accept-Ranges: bytes\r\n"
        @"Connection: close\r\n"
        @"\r\n",
        length, start, end, total];
    if (![self writeAll:client data:[head dataUsingEncoding:NSUTF8StringEncoding]]) {
        return;
    }
    double bytesPerSecond = (_relayDuration > 0 && total > 0)
        ? (double)total / _relayDuration
        : 0;
    const NSTimeInterval lead = 60.0;
    NSTimeInterval began = CFAbsoluteTimeGetCurrent();
    long long at = start;
    NSData *piece = first;
    first = nil;
    while (at <= end) {
        @autoreleasepool {
            if (![self relayIsCurrent:mine]) {
                return;
            }
            while (bytesPerSecond > 0) {
                NSTimeInterval sent = (double)(at - start) / bytesPerSecond;
                NSTimeInterval spent = CFAbsoluteTimeGetCurrent() - began;
                if (sent <= spent + lead) {
                    break;
                }
                usleep(200 * 1000);
                if (![self relayIsCurrent:mine]) {
                    return;
                }
            }
            if (piece == nil) {
                piece = [self relayFetch:remote from:at to:MIN(at + step - 1, end)];
                if ([piece length] == 0) {
                    return;
                }
            }
            if (at + (long long)[piece length] - 1 > end) {
                piece = [piece subdataWithRange:NSMakeRange(0, (NSUInteger)(end - at + 1))];
            }
            if (![self writeAll:client data:piece]) {
                return;
            }
            at += (long long)[piece length];
            piece = nil;
        }
    }
}
- (BOOL)relayIsCurrent:(NSUInteger)ticket {
    @synchronized (_lock) {
        return (ticket == _relayTicket && [_relay length] > 0);
    }
}
- (NSData *)relayFetch:(NSString *)remote from:(long long)from to:(long long)to {
    NSMutableURLRequest *outgoing =
        YTRequest(remote, NSURLRequestReloadIgnoringLocalCacheData, 30.0);
    if (outgoing == nil) {
        return nil;
    }
    [outgoing setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", from, to]
    forHTTPHeaderField:@"Range"];
    [outgoing setValue:[YTApi mediaUserAgent] forHTTPHeaderField:@"User-Agent"];
    [outgoing setHTTPShouldHandleCookies:NO];
    YTHttpResponse *response = [YTHttp send:outgoing bodyLimit:0 caching:NO];
    if (![response isSuccessful] || [response.body length] == 0) {
        NSLog(@"[YouTube/Прокси] Склеенный поток %lld-%lld не забрался: код %ld%@",
              from, to, (long)response.statusCode, [YTStreams signatureNote:remote]);
        [self explainRefusal:response.statusCode url:remote];
        return nil;
    }
    long long total = [self totalFromContentRange:response];
    if (total > 0) {
        _relayTotal = total;
    }
    return response.body;
}
- (long long)totalFromContentRange:(YTHttpResponse *)response {
    NSString *value = nil;
    for (NSString *key in response.headers) {
        if ([key caseInsensitiveCompare:@"Content-Range"] == NSOrderedSame) {
            value = [response.headers objectForKey:key];
            break;
        }
    }
    NSRange slash = [value rangeOfString:@"/" options:NSBackwardsSearch];
    if (slash.location == NSNotFound) {
        return 0;
    }
    return [[value substringFromIndex:slash.location + 1] longLongValue];
}
- (NSString *)relayUrl:(NSString *)remote duration:(NSTimeInterval)duration {
    [self close];
    if ([remote length] == 0) {
        return nil;
    }
    if (![self ensureListening]) {
        return nil;
    }
    @synchronized (_lock) {
        _relay = [remote copy];
        _relayDuration = duration;
        _session++;
    }
    NSLog(@"[YouTube/Прокси] Передатчик склеенного потока поднят");
    return [NSString stringWithFormat:@"http://127.0.0.1:%u/%lu/r.mp4",
            _port, (unsigned long)_session];
}
#pragma mark Скачивание кусков
- (NSData *)fetch:(NSString *)url from:(uint64_t)from to:(uint64_t)to {
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestReloadIgnoringLocalCacheData, 30.0);
    if (request == nil) {
        return nil;
    }
    [request setValue:[NSString stringWithFormat:@"bytes=%llu-%llu", from, to]
   forHTTPHeaderField:@"Range"];
    [request setValue:[YTApi mediaUserAgent] forHTTPHeaderField:@"User-Agent"];
    [request setHTTPShouldHandleCookies:NO];
    YTHttpResponse *response = [YTHttp send:request bodyLimit:0 caching:NO];
    if (![response isSuccessful] && response.statusCode >= 200 &&
        response.statusCode < 400) {
        NSLog(@"[YouTube/Прокси] Кусок %llu-%llu оборвался — повторяем", from, to);
        response = [YTHttp send:request bodyLimit:0 caching:NO];
    }
    if (![response isSuccessful]) {
        NSLog(@"[YouTube/Прокси] Кусок %llu-%llu не забрался: код %ld%@",
              from, to, (long)response.statusCode, [YTStreams signatureNote:url]);
        [self explainRefusal:response.statusCode url:url];
        if (response.statusCode == 403) {
            NSString *fresh = [self refreshedUrlFor:url];
            if ([fresh length] > 0 && ![fresh isEqualToString:url]) {
                NSLog(@"[YouTube/Прокси] Повторяем кусок %llu-%llu по свежей ссылке",
                      from, to);
                return [self fetchOnce:fresh from:from to:to];
            }
        }
        return nil;
    }
    return response.body;
}
- (NSData *)fetchOnce:(NSString *)url from:(uint64_t)from to:(uint64_t)to {
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestReloadIgnoringLocalCacheData, 30.0);
    if (request == nil) {
        return nil;
    }
    [request setValue:[NSString stringWithFormat:@"bytes=%llu-%llu", from, to]
   forHTTPHeaderField:@"Range"];
    [request setValue:[YTApi mediaUserAgent] forHTTPHeaderField:@"User-Agent"];
    [request setHTTPShouldHandleCookies:NO];
    YTHttpResponse *response = [YTHttp send:request bodyLimit:0 caching:NO];
    if (![response isSuccessful]) {
        NSLog(@"[YouTube/Прокси] И свежая ссылка отказала: код %ld%@",
              (long)response.statusCode, [YTStreams signatureNote:url]);
        return nil;
    }
    return response.body;
}
- (void)setUrlRefresher:(NSDictionary *(^)(void))refresher {
    @synchronized (_lock) {
        _urlRefresher = [refresher copy];
        _refreshedAt = 0;
    }
}
- (NSString *)refreshedUrlFor:(NSString *)url {
    NSDictionary *(^refresher)(void) = nil;
    @synchronized (_lock) {
        if (CFAbsoluteTimeGetCurrent() - _refreshedAt < 10.0) {
            return [self freshTwinOf:url];
        }
        refresher = _urlRefresher;
    }
    if (refresher == nil) {
        return nil;
    }
    NSDictionary *fresh = refresher();
    @synchronized (_lock) {
        _refreshedAt = CFAbsoluteTimeGetCurrent();
        NSString *video = [fresh objectForKey:@"video"];
        NSString *audio = [fresh objectForKey:@"audio"];
        _staleVideoUrl = [_video.url copy];
        _staleAudioUrl = [_audio.url copy];
        if ([video length] > 0) { _video.url = video; }
        if ([audio length] > 0) { _audio.url = audio; }
        NSLog(@"[YouTube/Прокси] Ссылки обновлены: видео %@, звук %@",
              [video length] > 0 ? @"есть" : @"нет",
              [audio length] > 0 ? @"есть" : @"нет");
        return [self freshTwinOf:url];
    }
}
- (NSString *)freshTwinOf:(NSString *)url {
    if ([url length] == 0) {
        return nil;
    }
    if ([url isEqualToString:_staleVideoUrl] ||
        (_video != nil && [url isEqualToString:_video.url])) {
        return _video.url;
    }
    if ([url isEqualToString:_staleAudioUrl] ||
        (_audio != nil && [url isEqualToString:_audio.url])) {
        return _audio.url;
    }
    return nil;
}
- (NSData *)fetch:(NSString *)url rangeStart:(NSString *)start end:(NSString *)end {
    if ([start length] == 0 || [end length] == 0) {
        return nil;
    }
    return [self fetch:url
                  from:(uint64_t)[start longLongValue]
                    to:(uint64_t)[end longLongValue]];
}
- (void)explainRefusal:(NSInteger)status url:(NSString *)url {
    if (status != 403) {
        return;
    }
    @synchronized (_lock) {
        if (_explained) {
            return;
        }
        _explained = YES;
    }
    NSRange found = [url rangeOfString:@"&ip="];
    if (found.location == NSNotFound) {
        return;
    }
    NSString *signed_ = [url substringFromIndex:NSMaxRange(found)];
    NSRange stop = [signed_ rangeOfString:@"&"];
    if (stop.location != NSNotFound) {
        signed_ = [signed_ substringToIndex:stop.location];
    }
    NSString *now = [YTApi probeSeenIp];
    if ([now length] == 0) {
        NSLog(@"[YouTube/Прокси] Ссылка подписана на %@; свежий адрес узнать не вышло",
              signed_);
        return;
    }
    if ([now isEqualToString:signed_]) {
        NSLog(@"[YouTube/Прокси] Выход в сеть тот же (%@) — отказ не из-за адреса", now);
    } else {
        NSLog(@"[YouTube/Прокси] Выход в сеть сменился: ссылка подписана на %@, "
              @"а сейчас мы %@ — раздача отказывает именно поэтому", signed_, now);
        @synchronized (_lock) {
            _refusedByAddress = YES;
        }
    }
}
#pragma mark Подготовка
- (NSString *)openWithSabr:(YTSabr *)sabr {
    [self close];
    if (sabr == nil || ![self ensureListening]) {
        return nil;
    }
    YTTrackInit *videoInit = [YTMp4 parseInit:[sabr videoInit]];
    YTTrackInit *audioInit = [YTMp4 parseInit:[sabr audioInit]];
    if (videoInit == nil || ![videoInit isVideo]) {
        NSLog(@"[YouTube/Прокси] Заголовок видеодорожки подачи не разобран");
        return nil;
    }
    if (audioInit == nil) {
        NSLog(@"[YouTube/Прокси] Заголовок звука подачи не разобран — играем без звука");
    }
    if (sabr.liveMode) {
        return [self openLiveWithSabr:sabr
                            videoInit:videoInit
                            audioInit:audioInit];
    }
    NSInteger count = [sabr videoSegmentCount];
    NSTimeInterval total = [sabr duration];
    uint32_t indexScale = 0;
    NSArray *map = [YTMp4 parseSidx:[sabr videoInit] firstOffset:0 timescale:&indexScale];
    NSMutableArray *starts = nil;
    NSMutableArray *spans = nil;
    if ([map count] > 0 && indexScale > 0) {
        starts = [NSMutableArray arrayWithCapacity:[map count]];
        spans = [NSMutableArray arrayWithCapacity:[map count]];
        NSTimeInterval at = 0;
        for (YTSidxEntry *entry in map) {
            NSTimeInterval span = (NSTimeInterval)entry.duration / (NSTimeInterval)indexScale;
            if (span <= 0) {
                starts = nil;
                spans = nil;
                break;
            }
            [starts addObject:[NSNumber numberWithDouble:at]];
            [spans addObject:[NSNumber numberWithDouble:span]];
            at += span;
        }
        if ([starts count] > 0) {
            NSLog(@"[YouTube/Прокси] Карта фрагментов из заголовка: %lu кусков, "
                  @"всего %.0f с (подача обещала %ld и %.0f с)",
                  (unsigned long)[starts count], at, (long)count, total);
            count = (NSInteger)[starts count];
            if (at > 0) {
                total = at;
            }
        }
    }
    NSTimeInterval step = (count > 0 && total > 0)
        ? total / (NSTimeInterval)count
        : [sabr videoSegmentDuration:1];
    if (count <= 0 || step <= 0) {
        NSLog(@"[YouTube/Прокси] Подача не сказала, сколько фрагментов и какой длины");
        return nil;
    }
    NSMutableString *playlist = [NSMutableString string];
    NSTimeInterval longest = step;
    for (NSNumber *span in spans) {
        longest = MAX(longest, [span doubleValue]);
    }
    [playlist appendString:@"#EXTM3U\n#EXT-X-VERSION:3\n"];
    [playlist appendString:@"#EXT-X-INDEPENDENT-SEGMENTS\n"];
    [playlist appendFormat:@"#EXT-X-TARGETDURATION:%ld\n", (long)(longest + 0.999)];
    [playlist appendString:@"#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n"];
    @synchronized (_lock) {
        _sabr = sabr;
        _sabrVideoInit = videoInit;
        _sabrVideoInitItag = [sabr videoInitItag];
        _sabrAudioInit = audioInit;
        _sabrStep = step;
        _sabrCount = count;
        _sabrStarts = [starts copy];
        _sabrSpans = [spans copy];
        _duration = total;
        _session++;
    }
    for (NSInteger i = 0; i < count; i++) {
        NSTimeInterval span = ([_sabrSpans count] > (NSUInteger)i)
            ? [[_sabrSpans objectAtIndex:i] doubleValue]
            : step;
        [playlist appendFormat:@"#EXTINF:%.3f,\n/%lu/s/%ld.ts\n",
            span, (unsigned long)_session, (long)i];
    }
    [playlist appendString:@"#EXT-X-ENDLIST\n"];
    @synchronized (_lock) {
        _playlist = playlist;
    }
    NSLog(@"[YouTube/Прокси] Подача готова: %ld кусков по %.1f с, всего %.0f с, "
          @"звук %@", (long)count, step, total, audioInit != nil ? @"есть" : @"НЕТ");
    return [self playbackUrlWithVideo:videoInit audio:audioInit frames:0];
}
- (NSTimeInterval)liveStartFor:(NSInteger)sequence span:(NSTimeInterval)span {
    @synchronized (_lock) {
        if (_liveTimeline == nil) {
            _liveTimeline = [NSMutableDictionary dictionary];
            _liveClock = 10.0;
        }
        NSNumber *known = [_liveTimeline objectForKey:
            [NSNumber numberWithInteger:sequence]];
        if (known != nil) {
            return [known doubleValue];
        }
        NSTimeInterval start = _liveClock;
        _liveClock += (span > 0 ? span : 5.0);
        [_liveTimeline setObject:[NSNumber numberWithDouble:start]
                          forKey:[NSNumber numberWithInteger:sequence]];
        return start;
    }
}
- (NSString *)livePlaylistFor:(YTSabr *)sabr {
    NSArray *sequences = [sabr videoSequences];
    NSMutableArray *fresh = [NSMutableArray array];
    for (NSNumber *number in sequences) {
        NSInteger sequence = [number integerValue];
        NSTimeInterval span = [sabr videoSegmentDuration:sequence];
        if (span > 0) {
            [fresh addObject:[NSArray arrayWithObjects:
                number, [NSNumber numberWithDouble:span], nil]];
        }
    }
    @synchronized (_lock) {
        if (_liveLast == 0 && [fresh count] > 0) {
            NSInteger runStart = 0;
            NSInteger runLength = 0;
            NSInteger bestStart = 0;
            NSInteger bestLength = 0;
            NSInteger previous = 0;
            for (NSArray *pair in fresh) {
                NSInteger sequence = [[pair objectAtIndex:0] integerValue];
                if (previous != 0 && sequence == previous + 1) {
                    runLength++;
                } else {
                    runStart = sequence;
                    runLength = 1;
                }
                if (runLength >= bestLength) {
                    bestStart = runStart;
                    bestLength = runLength;
                }
                previous = sequence;
            }
            if (_liveStartWaitAt <= 0) {
                _liveStartWaitAt = [NSDate timeIntervalSinceReferenceDate];
            }
            BOOL waited =
                ([NSDate timeIntervalSinceReferenceDate] - _liveStartWaitAt > 6.0);
            if (bestLength < 3 && !waited) {
                return nil;
            }
            if (bestLength < 3 && [fresh count] > 0) {
                NSInteger newest = [[[fresh lastObject] objectAtIndex:0] integerValue];
                NSInteger lowest = newest;
                for (NSArray *pair in fresh) {
                    NSInteger candidate = [[pair objectAtIndex:0] integerValue];
                    if (newest - candidate <= 24 && candidate < lowest) {
                        lowest = candidate;
                    }
                }
                bestStart = lowest;
            }
            if (bestStart > 0) {
                NSLog(@"[YouTube/Прокси] Эфир: начинаем список с №%ld "
                      @"(сплошных кусков %ld)", (long)bestStart, (long)bestLength);
                _liveLast = bestStart - 1;
            }
        }
        for (NSArray *pair in fresh) {
            NSInteger sequence = [[pair objectAtIndex:0] integerValue];
            NSTimeInterval span = [[pair objectAtIndex:1] doubleValue];
            if (_liveLast != 0 && sequence <= _liveLast) {
                continue;
            }
            if (_liveLast != 0 && sequence > _liveLast + 1) {
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                if (_liveGapAt <= 0 || _liveGapAfter != _liveLast) {
                    _liveGapAt = now;
                    _liveGapAfter = _liveLast;
                }
                if (now - _liveGapAt < 8.0) {
                    break;
                }
                NSLog(@"[YouTube/Прокси] Эфир: куска №%ld нет восемь секунд — "
                      @"переступаем, в списке дальше №%ld",
                      (long)(_liveLast + 1), (long)sequence);
                _liveGapAt = 0;
                _liveGapAfter = 0;
            }
            if (_liveLines == nil) {
                _liveLines = [NSMutableArray array];
            }
            if (_liveFirst == 0) {
                _liveFirst = sequence;
            }
            [_liveLines addObject:[NSString stringWithFormat:
                @"#EXTINF:%.3f,\n/%lu/s/%ld.ts\n",
                span, (unsigned long)_session, (long)(sequence - 1)]];
            _liveLast = sequence;
            _liveLongest = MAX(_liveLongest, span);
        }
        if ([_liveLines count] == 0) {
            return nil;
        }
        NSMutableString *playlist = [NSMutableString string];
        [playlist appendString:@"#EXTM3U\n#EXT-X-VERSION:3\n"];
        [playlist appendString:@"#EXT-X-PLAYLIST-TYPE:EVENT\n"];
        [playlist appendString:@"#EXT-X-INDEPENDENT-SEGMENTS\n"];
        [playlist appendFormat:@"#EXT-X-TARGETDURATION:%ld\n",
            (long)(_liveLongest + 0.999)];
        [playlist appendFormat:@"#EXT-X-MEDIA-SEQUENCE:%ld\n",
            (long)(_liveFirst - 1)];
        for (NSString *line in _liveLines) {
            [playlist appendString:line];
        }
        if (_liveEnded) {
            [playlist appendString:@"#EXT-X-ENDLIST\n"];
        }
        return playlist;
    }
}
- (YTSabr *)liveSabr {
    @synchronized (_lock) {
        return _sabrLive ? _sabr : nil;
    }
}
- (BOOL)renewLiveSabr:(YTSabr *)sabr {
    if (sabr == nil || ![sabr liveMode]) {
        return NO;
    }
    YTTrackInit *videoInit = [YTMp4 parseInit:[sabr videoInit]];
    YTTrackInit *audioInit = [YTMp4 parseInit:[sabr audioInit]];
    if (videoInit == nil || ![videoInit isVideo]) {
        NSLog(@"[YouTube/Прокси] Новая подача без заголовка видео — оставляем старую");
        return NO;
    }
    NSUInteger session = 0;
    @synchronized (_lock) {
        if (!_sabrLive || _liveEnded) {
            return NO;
        }
        if (_liveFilledEver > 0) {
            [sabr setLiveStartHint:MAX(0.0, _liveFilledEver - 10.0)];
        }
        _sabr = sabr;
        _sabrVideoInit = videoInit;
        _sabrVideoInitItag = [sabr videoInitItag];
        if (audioInit != nil) {
            _sabrAudioInit = audioInit;
        }
        _liveEmpties = 0;
        _liveRestartAt = 0;
        _liveRateWall = 0;
        _liveRateMedia = 0;
        _liveLagRuns = 0;
        _liveLagAt = 0;
        _liveLagFilled = 0;
        _liveFedAt = [NSDate timeIntervalSinceReferenceDate];
        session = _session;
    }
    NSLog(@"[YouTube/Прокси] Эфир: подача заменена на свежую, показ не тронут");
    [NSThread detachNewThreadSelector:@selector(pumpLive:)
                             toTarget:self
                           withObject:@[sabr, @(session)]];
    return YES;
}
- (NSString *)openLiveWithSabr:(YTSabr *)sabr
                     videoInit:(YTTrackInit *)videoInit
                     audioInit:(YTTrackInit *)audioInit {
    @synchronized (_lock) {
        _sabr = sabr;
        _sabrVideoInit = videoInit;
        _sabrVideoInitItag = [sabr videoInitItag];
        _sabrAudioInit = audioInit;
        _sabrLive = YES;
        _duration = 0;
        _liveLines = nil;
        _liveTimeline = nil;
        _liveClock = 0;
        _liveEmpties = 0;
        _liveRestartAt = 0;
        _liveRateWall = 0;
        _liveRateMedia = 0;
        _liveLagRuns = 0;
        _liveLagAt = 0;
        _liveLagFilled = 0;
        _liveEnded = NO;
        _liveFedAt = [NSDate timeIntervalSinceReferenceDate];
        _liveFirst = 0;
        _liveLast = 0;
        _liveLongest = 0;
        _liveServed = 0;
        _liveFilledEver = 0;
        _liveGapAt = 0;
        _liveGapAfter = 0;
        _liveStartWaitAt = 0;
        _session++;
    }
    NSTimeInterval begun = [NSDate timeIntervalSinceReferenceDate];
    NSString *playlist = nil;
    for (int wait = 0; wait < 24; wait++) {
        playlist = [self livePlaylistFor:sabr];
        NSUInteger ready = 0;
        if (playlist != nil) {
            NSRange from = NSMakeRange(0, [playlist length]);
            while (from.length > 0) {
                NSRange hit = [playlist rangeOfString:@"#EXTINF" options:0 range:from];
                if (hit.location == NSNotFound) {
                    break;
                }
                ready++;
                NSUInteger next = hit.location + hit.length;
                from = NSMakeRange(next, [playlist length] - next);
            }
        }
        NSTimeInterval spent = [NSDate timeIntervalSinceReferenceDate] - begun;
        if (playlist != nil && (ready >= 4 || spent > 4.0)) {
            break;
        }
        NSTimeInterval from = [sabr liveNextTime];
        if (from <= 0) {
            from = [sabr liveHeadSeconds] > 0
                ? [sabr liveHeadSeconds] : [sabr liveStartSeconds];
        }
        if (![sabr requestMoreFrom:from]) {
            [NSThread sleepForTimeInterval:0.25];
        }
    }
    playlist = [self livePlaylistFor:sabr];
    if (playlist == nil) {
        NSLog(@"[YouTube/Прокси] Эфир: кусков так и не набралось");
        return nil;
    }
    @synchronized (_lock) {
        _playlist = playlist;
    }
    NSLog(@"[YouTube/Прокси] Эфир готов, звук %@",
          audioInit != nil ? @"есть" : @"НЕТ");
    [NSThread detachNewThreadSelector:@selector(pumpLive:)
                             toTarget:self
                           withObject:@[sabr, @(_session)]];
    return [self playbackUrlWithVideo:videoInit audio:audioInit frames:0];
}
- (void)pumpLive:(NSArray *)pair {
    YTSabr *sabr = [pair objectAtIndex:0];
    NSUInteger session = [[pair objectAtIndex:1] unsignedIntegerValue];
    NSTimeInterval saidAt = 0;
    while (YES) {
        @autoreleasepool {
            BOOL mine = NO;
            @synchronized (_lock) {
                mine = (session == _session && sabr == _sabr && _sabrLive && !_liveEnded);
            }
            if (!mine) {
                return;
            }
            NSInteger served = 0;
            @synchronized (_lock) {
                served = _liveServed;
            }
            NSArray *held = nil;
            @synchronized (sabr) {
                held = [sabr videoSequences];
            }
            NSInteger ahead = 0;
            for (NSNumber *number in held) {
                if ([number integerValue] == served + ahead + 1) {
                    ahead++;
                }
            }
            if (served > 0 && ahead >= 20) {
                [NSThread sleepForTimeInterval:1.0];
                continue;
            }
            NSTimeInterval from = 0;
            NSUInteger before = 0;
            NSUInteger liveBefore = 0;
            NSMutableURLRequest *request = nil;
            @synchronized (sabr) {
                from = [sabr liveNextTime];
                if (from <= 0) {
                    from = [sabr liveHeadSeconds] > 0
                        ? [sabr liveHeadSeconds] : [sabr liveStartSeconds];
                }
                before = [sabr delivered];
                liveBefore = [sabr received];
                request = [sabr prepareRequestFrom:from];
            }
            YTHttpResponse *response = (request != nil) ? [sabr perform:request] : nil;
            BOOL got = NO;
            BOOL alive = NO;
            @synchronized (sabr) {
                if (response != nil) {
                    [sabr absorb:response];
                }
                got = ([sabr delivered] > before);
                alive = ([sabr received] > liveBefore);
                NSTimeInterval filledNow = [sabr liveFilledSeconds];
                @synchronized (_lock) {
                    _liveFilledEver = MAX(_liveFilledEver, filledNow);
                }
            }
            _liveGot = got;
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (alive) {
                _liveEmpties = 0;
                @synchronized (_lock) {
                    _liveFedAt = now;
                }
            }
            NSTimeInterval mediaNow = [sabr liveFilledSeconds];
            if (_liveRateWall <= 0 || mediaNow < _liveRateMedia) {
                _liveRateWall = now;
                _liveRateMedia = mediaNow;
            }
            NSTimeInterval headNow = [sabr liveHeadSeconds];
            NSTimeInterval lag = (headNow > 0 && mediaNow > 0)
                ? headNow - mediaNow : 0.0;
            BOOL slipping = NO;
            if (_liveLagAt > 0) {
                NSTimeInterval wallStep = now - _liveLagAt;
                NSTimeInterval mediaStep = mediaNow - _liveLagFilled;
                slipping = (wallStep > 0.5 && mediaStep < wallStep * 0.9);
            }
            if (_liveLagAt <= 0 || now - _liveLagAt > 0.5) {
                _liveLagAt = now;
                _liveLagFilled = mediaNow;
            }
            if (lag > 25.0 && slipping) {
                _liveLagRuns++;
            } else if (!slipping || lag <= 25.0) {
                _liveLagRuns = 0;
            }
            BOOL losing = (_liveLagRuns >= 3);
            if (losing) {
                NSLog(@"[YouTube/Прокси] Эфир: набранное отстало от края на "
                      @"%.0f с и не нагоняет третий замер кряду — пересаживаемся",
                      lag);
            }
            if (!losing && now - _liveRateWall >= 30.0) {
                NSTimeInterval wallRun = now - _liveRateWall;
                NSTimeInterval mediaRun = mediaNow - _liveRateMedia;
                losing = (mediaRun < wallRun * 0.8);
                if (losing) {
                    NSLog(@"[YouTube/Прокси] Эфир: за %.0f с набрали только "
                          @"%.0f с показа — пересаживаемся заранее",
                          wallRun, mediaRun);
                }
                _liveRateWall = now;
                _liveRateMedia = mediaNow;
            }
            if ((losing || (!alive && now - _liveFedAt > 8.0))
                && now - _liveRestartAt > 15.0) {
                _liveEmpties = 0;
                _liveRestartAt = now;
                _liveRateWall = 0;
                _liveLagRuns = 0;
                _liveLagAt = 0;
                @synchronized (sabr) {
                    [sabr restartSession];
                }
            }
            if (!got && now - saidAt > 10.0) {
                saidAt = now;
                NSLog(@"[YouTube/Прокси] Эфир молчит: просим с %.0f с, "
                      @"край %.0f с, сервер просит ждать %lld мс",
                      from, [sabr liveHeadSeconds], [sabr backoffMs]);
            }
        }
        NSTimeInterval wait = [sabr backoffMs] / 1000.0;
        [NSThread sleepForTimeInterval:
            _liveGot ? 0.3 : MIN(6.0, MAX(0.5, wait))];
    }
}
- (NSString *)playbackUrlWithVideo:(YTTrackInit *)videoInit
                             audio:(YTTrackInit *)audioInit
                            frames:(NSInteger)frames {
    return [NSString stringWithFormat:@"http://127.0.0.1:%u/%lu/p.m3u8",
            _port, (unsigned long)_session];
}
- (BOOL)isLive {
    @synchronized (_lock) {
        return _sabrLive && !_liveEnded;
    }
}
- (NSTimeInterval)liveLagSeconds {
    @synchronized (_lock) {
        if (!_sabrLive || _sabr == nil) {
            return 0;
        }
        NSTimeInterval head = [_sabr liveHeadSeconds];
        return (head > 0 && _liveFilledEver > 0) ? head - _liveFilledEver : 0;
    }
}
- (NSTimeInterval)liveFilledSeconds {
    @synchronized (_lock) {
        return _liveFilledEver;
    }
}
- (NSTimeInterval)liveStarvedSeconds {
    @synchronized (_lock) {
        if (!_sabrLive || _liveEnded) {
            return 0;
        }
        return [NSDate timeIntervalSinceReferenceDate] - _liveFedAt;
    }
}
- (void)endLive {
    @synchronized (_lock) {
        if (!_sabrLive || _liveEnded) {
            return;
        }
        _liveEnded = YES;
    }
    NSLog(@"[YouTube/Прокси] Эфир завершён — список закрыт");
}
- (BOOL)hasAudio {
    @synchronized (_lock) {
        return _sabrAudioInit != nil || _audioInit != nil;
    }
}
- (BOOL)sabrAbandoned:(YTSabr *)sabr {
    if (sabr == nil || [sabr liveMode]) {
        return NO;
    }
    @synchronized (_lock) {
        return sabr != _sabr;
    }
}
- (NSData *)buildSabrSegment:(NSInteger)index {
    YTSabr *sabr = nil;
    YTTrackInit *videoInit = nil;
    YTTrackInit *audioInit = nil;
    @synchronized (_lock) {
        sabr = _sabr;
        videoInit = _sabrVideoInit;
        audioInit = _sabrAudioInit;
    }
    if (sabr == nil) {
        return nil;
    }
    NSInteger liveItag = [sabr videoInitItag];
    if (liveItag != 0 && liveItag != _sabrVideoInitItag) {
        YTTrackInit *fresh = [YTMp4 parseInit:[sabr videoInit]];
        if (fresh != nil && [fresh isVideo]) {
            @synchronized (_lock) {
                _sabrVideoInit = fresh;
                _sabrVideoInitItag = liveItag;
            }
            videoInit = fresh;
            NSLog(@"[YouTube/Прокси] Дорожка сменилась на itag %ld — "
                  @"заголовок перечитан", (long)liveItag);
        }
    }
    NSInteger sequence = index + 1;
    if ([sabr liveMode]) {
        for (NSInteger attempt = 0; attempt < 40; attempt++) {
            BOOL here = NO;
            @synchronized (sabr) {
                here = ([sabr videoSegment:sequence] != nil);
            }
            if (here) {
                break;
            }
            [NSThread sleepForTimeInterval:0.25];
        }
    }
    @synchronized (sabr) {
        return [self buildSabrSegment:index
                             sequence:sequence
                                 sabr:sabr
                            videoInit:videoInit
                            audioInit:audioInit];
    }
}
- (BOOL)audioTimesKnownIn:(YTSabr *)sabr {
    NSArray *keys = [sabr audioSequences];
    if ([keys count] == 0) {
        return YES;
    }
    for (NSNumber *key in keys) {
        if ([sabr audioSegmentDuration:[key integerValue]] > 0) {
            return YES;
        }
    }
    return NO;
}
- (NSInteger)videoSequenceAt:(NSTimeInterval)time in:(YTSabr *)sabr {
    NSInteger nearest = 0;
    NSTimeInterval nearestStart = -HUGE_VAL;
    for (NSNumber *key in [sabr videoSequences]) {
        NSInteger n = [key integerValue];
        NSTimeInterval start = [sabr videoSegmentStart:n];
        NSTimeInterval length = [sabr videoSegmentDuration:n];
        if (length > 0 && start <= time + 0.05 && start + length > time + 0.05) {
            return n;
        }
        if (start <= time + 0.05 && start > nearestStart) {
            nearestStart = start;
            nearest = n;
        }
    }
    if (nearest != 0 && time - nearestStart <= _sabrStep) {
        return nearest;
    }
    return 0;
}
- (NSTimeInterval)audioCoverIn:(YTSabr *)sabr from:(NSTimeInterval)from {
    NSTimeInterval covered = from;
    for (NSNumber *key in [sabr audioSequences]) {
        NSInteger n = [key integerValue];
        NSTimeInterval start = [sabr audioSegmentStart:n];
        NSTimeInterval end = start + [sabr audioSegmentDuration:n];
        if (end <= covered + 0.01) {
            continue;
        }
        if (start > covered + 0.05) {
            break;
        }
        covered = end;
    }
    return covered;
}
- (void)waitAudio:(YTSabr *)sabr
             from:(NSTimeInterval)from
               to:(NSTimeInterval)to
            index:(NSInteger)index {
    if ([sabr liveMode]) {
        return;
    }
    for (NSInteger attempt = 0; attempt < 4; attempt++) {
        if ([self audioCoverIn:sabr from:from] >= to - 0.05 || [self sabrAbandoned:sabr]) {
            return;
        }
        if (![sabr requestMoreFrom:from]) {
            break;
        }
    }
    NSTimeInterval covered = [self audioCoverIn:sabr from:from];
    if (covered < to - 0.05) {
        NSLog(@"[YouTube/Прокси] Звука для куска %ld набрано %.1f с из %.1f",
              (long)index, covered - from, to - from);
    }
}
- (NSData *)buildSabrSegment:(NSInteger)index
                    sequence:(NSInteger)sequence
                        sabr:(YTSabr *)sabr
                   videoInit:(YTTrackInit *)videoInit
                   audioInit:(YTTrackInit *)audioInit {
    BOOL mapped = ([_sabrStarts count] > (NSUInteger)index);
    NSTimeInterval slot = mapped
        ? [[_sabrStarts objectAtIndex:index] doubleValue]
        : (NSTimeInterval)index * _sabrStep;
    if ([sabr liveMode]) {
        slot = [sabr videoSegmentStart:(index + 1)];
    }
    NSInteger found = 0;
    for (NSInteger attempt = 0; attempt < 6; attempt++) {
        if ([self sabrAbandoned:sabr]) {
            NSLog(@"[YouTube/Прокси] Подача сменилась — кусок %ld для прежней "
                  @"не собираем", (long)index);
            return nil;
        }
        if (mapped || [sabr liveMode]) {
            found = ([sabr videoSegment:sequence] != nil) ? sequence : 0;
        } else {
            found = [self videoSequenceAt:slot in:sabr];
        }
        if (found != 0) {
            break;
        }
        if ([sabr liveMode]) {
            [NSThread sleepForTimeInterval:0.5];
            continue;
        }
        NSTimeInterval ask = slot - (NSTimeInterval)MAX(0, attempt - 1) * _sabrStep;
        if (ask < 0) {
            ask = 0;
        }
        if (attempt == 1) {
            [sabr rewindTo:ask];
        }
        NSTimeInterval head = [sabr liveHeadSeconds];
        if ([sabr liveMode] && head > 0 && ask > head) {
            NSTimeInterval wait = MIN(ask - head, 5.0);
            NSLog(@"[YouTube/Прокси] Эфир: %.0f с ещё не снято (край %.0f) — "
                  @"ждём %.0f с", ask, head, wait);
            [NSThread sleepForTimeInterval:wait];
        }
        BOOL got = [sabr requestMoreFrom:ask];
        BOOL here = mapped
            ? ([sabr videoSegment:sequence] != nil)
            : ([self videoSequenceAt:slot in:sabr] != 0);
        if (got || here) {
            continue;
        }
        if ([sabr needsReload] && ![self sabrAbandoned:sabr] && [YTStreams renewSabr:sabr]) {
            continue;
        }
        NSTimeInterval pause = MAX(0.25, [sabr backoff]);
        NSLog(@"[YouTube/Прокси] Подача промолчала — ждём %.0f мс "
              @"и спрашиваем снова (попытка %ld)",
              pause * 1000.0, (long)(attempt + 1));
        [NSThread sleepForTimeInterval:pause];
        if (attempt >= 4) {
            break;
        }
    }
    if (found == 0 && [sabr liveMode]) {
        NSInteger nearest = 0;
        for (NSNumber *number in [sabr videoSequences]) {
            NSInteger candidate = [number integerValue];
            if (candidate >= sequence && (nearest == 0 || candidate < nearest)) {
                nearest = candidate;
            }
        }
        if (nearest != 0) {
            NSLog(@"[YouTube/Прокси] Эфир: куска №%ld нет — отдаём ближайший №%ld",
                  (long)sequence, (long)nearest);
            found = nearest;
        }
    }
    NSData *video = (found != 0) ? [sabr videoSegment:found] : nil;
    if (video == nil) {
        NSLog(@"[YouTube/Прокси] Подача не дала кусок %ld (время %.1f с)",
              (long)index, slot);
        if (![sabr liveMode]) {
            [[NSNotificationCenter defaultCenter] postNotificationName:YTSabrLostNotification
                                                                object:nil];
        }
        return nil;
    }
    if (![sabr liveMode] && fabs([sabr videoSegmentStart:found] - slot) > _sabrStep) {
        NSLog(@"[YouTube/Прокси] Кусок %ld (%.1f с) собран из фрагмента №%ld (%.1f с)",
              (long)index, slot, (long)found, [sabr videoSegmentStart:found]);
    }
    sequence = found;
    NSInteger fragmentItag = [sabr videoSegmentItag:found];
    if (fragmentItag > 0 && fragmentItag != _sabrVideoInitItag) {
        YTTrackInit *own = [self parsedInitForItag:fragmentItag sabr:sabr];
        if (own != nil) {
            videoInit = own;
        }
    }
    if (fragmentItag > 0 && ![sabr liveMode]) {
        @synchronized ([YTHlsProxy class]) {
            if (_shownItags == nil) {
                _shownItags = [[NSMutableDictionary alloc] init];
            }
            [_shownItags setObject:[NSNumber numberWithInteger:fragmentItag]
                            forKey:[NSNumber numberWithInteger:index]];
        }
    }
    NSMutableArray *samples = [NSMutableArray array];
    if (![self collectData:video init:videoInit isVideo:YES into:samples]) {
        return nil;
    }
    NSUInteger videoSamples = [samples count];
    if (audioInit != nil) {
        NSTimeInterval from = [sabr videoSegmentStart:sequence];
        NSTimeInterval span = [sabr videoSegmentDuration:sequence];
        if (span <= 0 && [_sabrSpans count] > (NSUInteger)index) {
            span = [[_sabrSpans objectAtIndex:index] doubleValue];
        }
        if (span <= 0) {
            span = _sabrStep;
        }
        NSTimeInterval need = from + span;
        NSTimeInterval to = need;
        if (![sabr liveMode] && index + 1 >= _sabrCount) {
            to = HUGE_VAL;
        }
        if ([self audioTimesKnownIn:sabr]) {
            [self waitAudio:sabr from:from to:need index:index];
        }
        for (NSNumber *key in [sabr audioSequences]) {
            NSInteger n = [key integerValue];
            NSTimeInterval start = [sabr audioSegmentStart:n];
            NSTimeInterval length = [sabr audioSegmentDuration:n];
            if (length > 0) {
                if (start + length <= from || start >= to) {
                    continue;
                }
                [self collectData:[sabr audioSegment:n]
                             init:audioInit
                          isVideo:NO
                             from:from
                               to:to
                           anchor:start
                             into:samples];
                continue;
            }
            [self collectData:[sabr audioSegment:n]
                         init:audioInit
                      isVideo:NO
                         from:from
                           to:to
                       anchor:-1
                         into:samples];
        }
    }
    NSTimeInterval keepBack = [sabr liveMode] ? (YTTightMemory() ? 10.0 : 30.0) : _sabrStep;
    [sabr forgetBefore:MAX(0.0, [sabr videoSegmentStart:sequence] - keepBack)];
    if (audioInit != nil && [samples count] == videoSamples) {
        NSLog(@"[YouTube/Прокси] Кусок %ld собран без звука: %lu кадров видео, "
              @"звуковых фрагментов под рукой %lu",
              (long)index, (unsigned long)videoSamples,
              (unsigned long)[[sabr audioSequences] count]);
    }
    if ([sabr liveMode]) {
        NSTimeInterval real = [sabr videoSegmentStart:sequence];
        NSTimeInterval mine = [self liveStartFor:sequence
                                            span:[sabr videoSegmentDuration:sequence]];
        if (real > 0) {
            for (YTPendingSample *sample in samples) {
                uint32_t scale = sample.scale > 0 ? sample.scale : 90000;
                int64_t shift = (int64_t)((real - mine) * (double)scale);
                sample.pts = (sample.pts > (uint64_t)shift)
                    ? sample.pts - shift : 0;
                sample.dts = (sample.dts > (uint64_t)shift)
                    ? sample.dts - shift : 0;
                sample.seconds -= (real - mine);
            }
        }
    }
    return [self muxSamples:samples
                      index:index
                  videoInit:videoInit
                  audioInit:audioInit];
}
- (NSString *)openWithVideo:(YTFormat *)video audio:(YTFormat *)audio {
    [self close];
    if (video == nil || [video.url length] == 0) {
        NSLog(@"[YouTube/Прокси] Нет видеодорожки");
        return nil;
    }
    if (![self ensureListening]) {
        return nil;
    }
    NSData *videoHeader = [self fetch:video.url
                           rangeStart:video.initialRangeStart
                                  end:video.initialRangeEnd];
    YTTrackInit *videoInit = [YTMp4 parseInit:videoHeader];
    if (videoInit == nil || ![videoInit isVideo]) {
        NSLog(@"[YouTube/Прокси] Заголовок видеодорожки не разобран");
        return nil;
    }
    YTTrackInit *audioInit = nil;
    if (audio != nil && [audio.url length] > 0) {
        NSData *audioHeader = [self fetch:audio.url
                               rangeStart:audio.initialRangeStart
                                      end:audio.initialRangeEnd];
        audioInit = [YTMp4 parseInit:audioHeader];
        if (audioInit == nil) {
            NSLog(@"[YouTube/Прокси] Заголовок звука не разобран — играем без звука");
        }
    }
    uint32_t videoScale = 0;
    NSData *videoIndex = [self fetch:video.url
                          rangeStart:video.indexRangeStart
                                 end:video.indexRangeEnd];
    uint64_t videoFirst = (uint64_t)[video.indexRangeEnd longLongValue] + 1;
    NSArray *videoFragments = [YTMp4 parseSidx:videoIndex
                                   firstOffset:videoFirst
                                     timescale:&videoScale];
    if ([videoFragments count] == 0 || videoScale == 0) {
        NSLog(@"[YouTube/Прокси] Карта фрагментов видео не разобрана");
        return nil;
    }
    NSArray *audioFragments = nil;
    uint32_t audioScale = 0;
    if (audioInit != nil) {
        NSData *audioIndex = [self fetch:audio.url
                              rangeStart:audio.indexRangeStart
                                     end:audio.indexRangeEnd];
        uint64_t audioFirst = (uint64_t)[audio.indexRangeEnd longLongValue] + 1;
        audioFragments = [YTMp4 parseSidx:audioIndex
                              firstOffset:audioFirst
                                timescale:&audioScale];
        if ([audioFragments count] == 0 || audioScale == 0) {
            NSLog(@"[YouTube/Прокси] Карта фрагментов звука не разобрана — играем без звука");
            audioInit = nil;
        }
    }
    NSArray *plan = [self planSegments:videoFragments
                            videoScale:videoScale
                        audioFragments:audioFragments
                            audioScale:audioScale];
    @synchronized (_lock) {
        _video = video;
        _audio = (audioInit != nil) ? audio : nil;
        _videoInit = videoInit;
        _audioInit = audioInit;
        _segments = plan;
        _session++;
        _playlist = [self buildPlaylist:plan];
    }
    NSLog(@"[YouTube/Прокси] Готово: %lu сегментов, %.0f с, %ldp%@",
          (unsigned long)[plan count], _duration, (long)video.height,
          audioInit != nil ? @"" : @", без звука");
    return [self playbackUrlWithVideo:videoInit
                                audio:audioInit
                               frames:video.fps];
}
- (NSArray *)planSegments:(NSArray *)videoFragments
               videoScale:(uint32_t)videoScale
           audioFragments:(NSArray *)audioFragments
               audioScale:(uint32_t)audioScale {
    NSMutableArray *plan = [NSMutableArray array];
    NSMutableArray *audioStarts = [NSMutableArray array];
    double running = 0;
    for (YTSidxEntry *entry in audioFragments) {
        [audioStarts addObject:[NSNumber numberWithDouble:running]];
        running += (double)entry.duration / (double)audioScale;
    }
    double videoStart = 0;
    NSUInteger audioCursor = 0;
    for (YTSidxEntry *fragment in videoFragments) {
        double duration = (double)fragment.duration / (double)videoScale;
        double videoEnd = videoStart + duration;
        BOOL isLast = (fragment == [videoFragments lastObject]);
        YTSegmentPlan *segment = [[YTSegmentPlan alloc] init];
        segment.start = videoStart;
        segment.duration = duration;
        segment.isLast = isLast;
        segment.videoFragment = fragment;
        NSMutableArray *audio = [NSMutableArray array];
        while (audioCursor < [audioStarts count]) {
            double start = [[audioStarts objectAtIndex:audioCursor] doubleValue];
            YTSidxEntry *entry = [audioFragments objectAtIndex:audioCursor];
            if (start + (double)entry.duration / (double)audioScale > videoStart) {
                break;
            }
            audioCursor++;
        }
        NSUInteger scan = audioCursor;
        while (scan < [audioStarts count]) {
            double start = [[audioStarts objectAtIndex:scan] doubleValue];
            if (!isLast && start >= videoEnd) {
                break;
            }
            [audio addObject:[audioFragments objectAtIndex:scan]];
            scan++;
        }
        segment.audioFragments = audio;
        [plan addObject:segment];
        videoStart = videoEnd;
    }
    _duration = videoStart;
    return plan;
}
- (NSString *)buildPlaylist:(NSArray *)plan {
    double longest = 0;
    for (YTSegmentPlan *segment in plan) {
        longest = MAX(longest, segment.duration);
    }
    NSMutableString *playlist = [NSMutableString string];
    [playlist appendString:@"#EXTM3U\n"];
    [playlist appendString:@"#EXT-X-VERSION:3\n"];
    [playlist appendString:@"#EXT-X-INDEPENDENT-SEGMENTS\n"];
    [playlist appendFormat:@"#EXT-X-TARGETDURATION:%.0f\n", ceil(longest)];
    [playlist appendString:@"#EXT-X-MEDIA-SEQUENCE:0\n"];
    [playlist appendString:@"#EXT-X-PLAYLIST-TYPE:VOD\n"];
    for (NSUInteger i = 0; i < [plan count]; i++) {
        YTSegmentPlan *segment = [plan objectAtIndex:i];
        [playlist appendFormat:@"#EXTINF:%.3f,\n", segment.duration];
        [playlist appendFormat:@"/%lu/s/%lu.ts\n",
            (unsigned long)_session, (unsigned long)i];
    }
    [playlist appendString:@"#EXT-X-ENDLIST\n"];
    return playlist;
}
#pragma mark Сборка сегмента
- (BOOL)collectFrom:(YTSidxEntry *)fragment
                url:(NSString *)url
               init:(YTTrackInit *)init
            isVideo:(BOOL)isVideo
               from:(NSTimeInterval)from
                 to:(NSTimeInterval)to
               into:(NSMutableArray *)samples {
    NSData *body = [self fetch:url
                          from:fragment.offset
                            to:fragment.offset + fragment.size - 1];
    return [self collectData:body
                        init:init
                     isVideo:isVideo
                        from:from
                          to:to
                        into:samples];
}
- (BOOL)collectData:(NSData *)body
               init:(YTTrackInit *)init
            isVideo:(BOOL)isVideo
               into:(NSMutableArray *)samples {
    return [self collectData:body
                        init:init
                     isVideo:isVideo
                        from:-HUGE_VAL
                          to:HUGE_VAL
                        into:samples];
}
- (BOOL)collectData:(NSData *)body
               init:(YTTrackInit *)init
            isVideo:(BOOL)isVideo
               from:(NSTimeInterval)from
                 to:(NSTimeInterval)to
               into:(NSMutableArray *)samples {
    return [self collectData:body
                        init:init
                     isVideo:isVideo
                        from:from
                          to:to
                      anchor:-1
                        into:samples];
}
- (BOOL)collectData:(NSData *)body
               init:(YTTrackInit *)init
            isVideo:(BOOL)isVideo
               from:(NSTimeInterval)from
                 to:(NSTimeInterval)to
             anchor:(NSTimeInterval)anchor
               into:(NSMutableArray *)samples {
    if ([body length] == 0) {
        return NO;
    }
    YTFragment *parsed = [YTMp4 parseFragment:body init:init];
    if (parsed == nil) {
        NSLog(@"[YouTube/Прокси] Фрагмент не разобран (%@)", isVideo ? @"видео" : @"звук");
        return NO;
    }
    const uint8_t *bytes = [body bytes];
    NSUInteger length = [body length];
    uint32_t scale = init.timescale > 0 ? init.timescale : 90000;
    uint64_t time = parsed.baseMediaDecodeTime;
    if (anchor >= 0) {
        time = (uint64_t)(anchor * (double)scale);
    }
    for (YTSample *sample in parsed.samples) {
        NSUInteger start = parsed.dataOffset + sample.offset;
        if (start + sample.size > length) {
            break;
        }
        double seconds = (double)time / (double)scale;
        if (seconds < from || seconds >= to) {
            time += sample.duration;
            continue;
        }
        YTPendingSample *pending = [[YTPendingSample alloc] init];
        pending.data = [NSData dataWithBytes:bytes + start length:sample.size];
        pending.dts = time;
        pending.scale = scale;
        int64_t presentation = (int64_t)time + sample.compositionOffset;
        pending.pts = presentation > 0 ? (uint64_t)presentation : 0;
        pending.isVideo = isVideo;
        pending.keyframe = sample.isSync;
        pending.seconds = seconds;
        [samples addObject:pending];
        time += sample.duration;
    }
    return YES;
}
- (NSData *)buildSegment:(YTSegmentPlan *)plan
                   index:(NSInteger)index
                   video:(YTFormat *)video
                   audio:(YTFormat *)audio
               videoInit:(YTTrackInit *)videoInit
               audioInit:(YTTrackInit *)audioInit {
    if (video == nil || videoInit == nil) {
        NSLog(@"[YouTube/Прокси] Сегмент %ld: поток уже закрыт", (long)index);
        return nil;
    }
    NSMutableArray *samples = [NSMutableArray array];
    if (![self collectFrom:plan.videoFragment
                       url:video.url
                      init:videoInit
                   isVideo:YES
                      from:-HUGE_VAL
                        to:HUGE_VAL
                      into:samples]) {
        NSLog(@"[YouTube/Прокси] Сегмент %ld: видео не забралось", (long)index);
        return nil;
    }
    if (audioInit != nil && audio != nil) {
        NSTimeInterval to = plan.isLast ? HUGE_VAL : plan.start + plan.duration;
        for (YTSidxEntry *fragment in plan.audioFragments) {
            if (![self collectFrom:fragment
                               url:audio.url
                              init:audioInit
                           isVideo:NO
                              from:plan.start
                                to:to
                              into:samples]) {
                NSLog(@"[YouTube/Прокси] Сегмент %ld: звук не забрался", (long)index);
                return nil;
            }
        }
    }
    return [self muxSamples:samples
                      index:index
                  videoInit:videoInit
                  audioInit:audioInit];
}
- (NSData *)muxSamples:(NSMutableArray *)samples
                 index:(NSInteger)index
             videoInit:(YTTrackInit *)videoInit
             audioInit:(YTTrackInit *)audioInit {
    if ([samples count] == 0) {
        NSLog(@"[YouTube/Прокси] Сегмент %ld: ни одного сэмпла", (long)index);
        return nil;
    }
    [samples sortUsingComparator:^NSComparisonResult(YTPendingSample *a, YTPendingSample *b) {
        if (a.seconds < b.seconds) { return NSOrderedAscending; }
        if (a.seconds > b.seconds) { return NSOrderedDescending; }
        if (a.isVideo == b.isVideo) { return NSOrderedSame; }
        return a.isVideo ? NSOrderedAscending : NSOrderedDescending;
    }];
    YTTsMuxer *muxer = [[YTTsMuxer alloc] initWithVideo:videoInit audio:audioInit];
    for (YTPendingSample *sample in samples) {
        if (sample.isVideo) {
            [muxer addVideoSample:sample.data
                              pts:sample.pts
                              dts:sample.dts
                         keyframe:sample.keyframe];
        } else {
            [muxer addAudioSample:sample.data pts:sample.pts];
        }
    }
    return [muxer finish];
}
#pragma mark Прочее
- (void)forgetShownTrack {
    @synchronized ([YTHlsProxy class]) {
        _shownItag = 0;
    }
}
- (YTTrackInit *)parsedInitForItag:(NSInteger)itag sabr:(YTSabr *)sabr {
    NSNumber *key = [NSNumber numberWithInteger:itag];
    @synchronized ([YTHlsProxy class]) {
        YTTrackInit *known = [_sabrInits objectForKey:key];
        if (known != nil) {
            return known;
        }
    }
    YTTrackInit *parsed = [YTMp4 parseInit:[sabr videoInitForItag:itag]];
    if (parsed == nil || ![parsed isVideo]) {
        return nil;
    }
    @synchronized ([YTHlsProxy class]) {
        if (_sabrInits == nil) {
            _sabrInits = [[NSMutableDictionary alloc] init];
        }
        [_sabrInits setObject:parsed forKey:key];
    }
    return parsed;
}
- (NSTimeInterval)trackChangeAt:(NSTimeInterval)now {
    YTSabr *sabr = nil;
    NSArray *starts = nil;
    NSTimeInterval step = 0;
    @synchronized (_lock) {
        sabr = _sabr;
        starts = _sabrStarts;
        step = _sabrStep;
    }
    if (sabr == nil) {
        return -1;
    }
    if ([sabr liveMode]) {
        return [sabr takeVideoTrackChanged] ? now : -1;
    }
    [sabr takeVideoTrackChanged];
    NSInteger index = -1;
    if ([starts count] > 0) {
        for (NSUInteger i = 0; i < [starts count]; i++) {
            if ([[starts objectAtIndex:i] doubleValue] > now + 0.05) {
                break;
            }
            index = (NSInteger)i;
        }
    } else if (step > 0) {
        index = (NSInteger)floor(now / step);
    }
    if (index < 0) {
        return -1;
    }
    NSInteger first = index;
    NSInteger itag = 0;
    NSInteger was = 0;
    @synchronized ([YTHlsProxy class]) {
        itag = [[_shownItags objectForKey:[NSNumber numberWithInteger:index]] integerValue];
        if (itag == 0 || itag == _shownItag) {
            return -1;
        }
        was = _shownItag;
        _shownItag = itag;
        if (was == 0) {
            return -1;
        }
        while (first > 0 &&
               [[_shownItags objectForKey:[NSNumber numberWithInteger:first - 1]] integerValue] == itag) {
            first--;
        }
    }
    NSTimeInterval boundary = ([starts count] > (NSUInteger)first)
        ? [[starts objectAtIndex:(NSUInteger)first] doubleValue]
        : (NSTimeInterval)first * step;
    NSTimeInterval from = (now - boundary <= 2.0) ? boundary : now;
    NSLog(@"[YouTube/Прокси] Показ дошёл до дорожки %ld (была %ld) на куске %ld — "
          @"перезавод с %.1f с", (long)itag, (long)was, (long)first, from);
    return from;
}
- (BOOL)stepDownVideo {
    YTSabr *sabr = nil;
    BOOL live = NO;
    @synchronized (_lock) {
        sabr = _sabr;
        live = _sabrLive;
    }
    if (live) {
        return NO;
    }
    return sabr != nil ? [sabr stepDownVideo] : NO;
}
- (BOOL)refusedByAddress {
    @synchronized (_lock) {
        return _refusedByAddress;
    }
}
- (NSUInteger)playerRequests {
    @synchronized (_lock) {
        return _playerRequests;
    }
}
- (NSString *)systemProxyNote {
    typedef CFDictionaryRef (*YTProxySettingsFunc)(void);
    typedef CFArrayRef (*YTProxiesForURLFunc)(CFURLRef url, CFDictionaryRef settings);
    YTProxySettingsFunc copySettings =
        (YTProxySettingsFunc)dlsym(RTLD_DEFAULT, "CFNetworkCopySystemProxySettings");
    YTProxiesForURLFunc copyProxies =
        (YTProxiesForURLFunc)dlsym(RTLD_DEFAULT, "CFNetworkCopyProxiesForURL");
    if (copySettings == NULL) {
        return @"узнать не у кого";
    }
    NSDictionary *settings = (__bridge_transfer NSDictionary *)copySettings();
    NSMutableArray *said = [NSMutableArray array];
    if ([[settings objectForKey:@"HTTPEnable"] boolValue]) {
        [said addObject:[NSString stringWithFormat:@"HTTP %@:%@",
            [settings objectForKey:@"HTTPProxy"], [settings objectForKey:@"HTTPPort"]]];
    }
    if ([[settings objectForKey:@"HTTPSEnable"] boolValue]) {
        [said addObject:[NSString stringWithFormat:@"HTTPS %@:%@",
            [settings objectForKey:@"HTTPSProxy"], [settings objectForKey:@"HTTPSPort"]]];
    }
    if ([[settings objectForKey:@"ProxyAutoConfigEnable"] boolValue]) {
        [said addObject:[NSString stringWithFormat:@"PAC %@",
            [settings objectForKey:@"ProxyAutoConfigURLString"]]];
    }
    if ([[settings objectForKey:@"ProxyAutoDiscoveryEnable"] boolValue]) {
        [said addObject:@"поиск WPAD"];
    }
    NSString *set = [said count] > 0 ? [said componentsJoinedByString:@", "] : @"нет";
    if (copyProxies == NULL || settings == nil) {
        return set;
    }
    NSURL *loopback = [NSURL URLWithString:
        [NSString stringWithFormat:@"http://127.0.0.1:%u/", _port]];
    NSArray *proxies = (__bridge_transfer NSArray *)
        copyProxies((__bridge CFURLRef)loopback, (__bridge CFDictionaryRef)settings);
    NSMutableArray *route = [NSMutableArray array];
    for (NSDictionary *proxy in proxies) {
        NSString *type = [proxy objectForKey:@"kCFProxyTypeKey"];
        if ([type isEqualToString:@"kCFProxyTypeNone"]) {
            [route addObject:@"напрямую"];
        } else if ([type isEqualToString:@"kCFProxyTypeAutoConfigurationURL"]) {
            [route addObject:@"как решит PAC"];
        } else {
            [route addObject:[NSString stringWithFormat:@"через %@:%@ (%@)",
                [proxy objectForKey:@"kCFProxyHostNameKey"],
                [proxy objectForKey:@"kCFProxyPortNumberKey"],
                type]];
        }
    }
    return [NSString stringWithFormat:@"%@; к 127.0.0.1 — %@", set,
        [route count] > 0 ? [route componentsJoinedByString:@", затем "] : @"не сказано"];
}
- (NSTimeInterval)duration {
    return _duration;
}
- (void)close {
    _sabrLive = NO;
    _liveTimeline = nil;
    _liveClock = 0;
    _liveLines = nil;
    _liveFirst = 0;
    _liveLast = 0;
    _liveLongest = 0;
    _liveServed = 0;
    @synchronized (_lock) {
        _session++;
        _video = nil;
        _audio = nil;
        _videoInit = nil;
        _audioInit = nil;
        _segments = nil;
        _playlist = nil;
        _duration = 0;
        _urlRefresher = nil;
        _refreshedAt = 0;
        _staleVideoUrl = nil;
        _staleAudioUrl = nil;
        _lastSegment = nil;
        _lastSegmentIndex = -1;
        _relay = nil;
        _sabr = nil;
        _sabrVideoInit = nil;
        _sabrVideoInitItag = 0;
        _sabrAudioInit = nil;
        _sabrCount = 0;
        _sabrStarts = nil;
        _sabrSpans = nil;
        @synchronized ([YTHlsProxy class]) {
            _shownItags = nil;
            _shownItag = 0;
            _sabrInits = nil;
        }
        _relayTicket++;
        _relayTotal = 0;
        _explained = NO;
        _refusedByAddress = NO;
        _playerRequests = 0;
    }
}
@end
