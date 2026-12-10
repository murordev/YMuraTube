#import "YTDownloads.h"
#import "YTApi.h"
#import "YTHttp.h"
#import "YTSabr.h"
#import "YTStreams.h"
#import "YTMp4Writer.h"
#import "YTStrings.h"
#import "YTVideoItem.h"
#import "YTSettings.h"
NSString *const YTDownloadsChangedNotification = @"YTDownloadsChanged";
static const NSTimeInterval YTDownloadTick = 0.5;
@interface YTDownloads (Places)
+ (NSString *)folder;
+ (NSString *)thumbsFolder;
@end
@implementation YTDownloadItem
- (float)progress {
    if (_complete) {
        return 1.0f;
    }
    if (_totalBytes <= 0) {
        return 0.0f;
    }
    float part = (float)_gotBytes / (float)_totalBytes;
    return part < 0 ? 0 : (part > 1 ? 1 : part);
}
- (NSString *)filePath {
    NSString *mark = _height > 0
        ? [NSString stringWithFormat:@"%ld", (long)_height] : @"ready";
    return [[YTDownloads folder] stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@_%@.mp4", _videoId, mark]];
}
- (NSString *)thumbnailPath {
    return [[YTDownloads thumbsFolder] stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@.jpg", _videoId]];
}
@end
@implementation YTDownloads
static NSMutableArray *YTItems = nil;
static NSMutableSet *YTBusyKeys = nil;
static NSMutableSet *YTStopKeys = nil;
static const NSUInteger YTDownloadAtOnce = 2;
static dispatch_queue_t YTDownloadQueue = NULL;
static dispatch_semaphore_t YTDownloadGate = NULL;
+ (void)ensureQueue {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        YTDownloadQueue = dispatch_queue_create("yt.downloads",
                                                DISPATCH_QUEUE_CONCURRENT);
        YTDownloadGate = dispatch_semaphore_create(YTDownloadAtOnce);
    });
}
#pragma mark Места на диске
+ (NSString *)folder {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *documents = [NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory, NSUserDomainMask, YES) lastObject];
        path = [documents stringByAppendingPathComponent:@"Downloads"];
        [[NSFileManager defaultManager] createDirectoryAtPath:path
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
    });
    return path;
}
+ (NSString *)thumbsFolder {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        path = [[self folder] stringByAppendingPathComponent:@"thumbs"];
        [[NSFileManager defaultManager] createDirectoryAtPath:path
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
    });
    return path;
}
+ (NSString *)indexPath {
    return [[self folder] stringByAppendingPathComponent:@"index.plist"];
}
#pragma mark Перечень
+ (NSMutableArray *)stored {
    @synchronized ([YTDownloads class]) {
        if (YTItems != nil) {
            return YTItems;
        }
        YTItems = [NSMutableArray array];
        NSArray *saved = [NSArray arrayWithContentsOfFile:[self indexPath]];
        for (NSDictionary *row in saved) {
            YTDownloadItem *item = [[YTDownloadItem alloc] init];
            item.videoId = [row objectForKey:@"videoId"];
            item.title = [row objectForKey:@"title"];
            item.channelTitle = [row objectForKey:@"channelTitle"];
            item.published = [row objectForKey:@"published"];
            item.viewCount = [row objectForKey:@"viewCount"];
            item.duration = [row objectForKey:@"duration"];
            item.thumbnailUrl = [row objectForKey:@"thumbnailUrl"];
            item.totalBytes = [[row objectForKey:@"totalBytes"] longLongValue];
            item.height = [[row objectForKey:@"height"] integerValue];
            item.audioTrack = [row objectForKey:@"audioTrack"];
            item.complete = [[row objectForKey:@"complete"] boolValue];
            item.addedAt = [[row objectForKey:@"addedAt"] doubleValue];
            if ([item.videoId length] == 0) {
                continue;
            }
            NSDictionary *about = [[NSFileManager defaultManager]
                attributesOfItemAtPath:[item filePath] error:NULL];
            item.gotBytes = (long long)[about fileSize];
            if (about == nil) {
                continue;
            }
            if (item.complete && ![self looksWhole:[item filePath]]) {
                NSLog(@"[YouTube/Скачано] %@ (%ldp) битый — убираем",
                      item.videoId, (long)item.height);
                [[NSFileManager defaultManager]
                    removeItemAtPath:[item filePath] error:NULL];
                continue;
            }
            [YTItems addObject:item];
        }
        [self sort];
        return YTItems;
    }
}
+ (void)sort {
    [YTItems sortUsingComparator:^NSComparisonResult(YTDownloadItem *a, YTDownloadItem *b) {
        if (a.addedAt > b.addedAt) { return NSOrderedAscending; }
        if (a.addedAt < b.addedAt) { return NSOrderedDescending; }
        return NSOrderedSame;
    }];
}
+ (void)save {
    @synchronized ([YTDownloads class]) {
        NSMutableArray *rows = [NSMutableArray array];
        for (YTDownloadItem *item in YTItems) {
            NSMutableDictionary *row = [NSMutableDictionary dictionary];
            [row setObject:item.videoId ?: @"" forKey:@"videoId"];
            [row setObject:item.title ?: @"" forKey:@"title"];
            [row setObject:item.channelTitle ?: @"" forKey:@"channelTitle"];
            [row setObject:item.published ?: @"" forKey:@"published"];
            [row setObject:item.viewCount ?: @"" forKey:@"viewCount"];
            [row setObject:item.duration ?: @"" forKey:@"duration"];
            [row setObject:item.thumbnailUrl ?: @"" forKey:@"thumbnailUrl"];
            [row setObject:[NSNumber numberWithLongLong:item.totalBytes]
                    forKey:@"totalBytes"];
            [row setObject:[NSNumber numberWithInteger:item.height]
                    forKey:@"height"];
            [row setObject:item.audioTrack ?: @"" forKey:@"audioTrack"];
            [row setObject:[NSNumber numberWithBool:item.complete]
                    forKey:@"complete"];
            [row setObject:[NSNumber numberWithDouble:item.addedAt]
                    forKey:@"addedAt"];
            [rows addObject:row];
        }
        [rows writeToFile:[self indexPath] atomically:YES];
    }
}
+ (NSArray *)items {
    @synchronized ([YTDownloads class]) {
        return [[self stored] copy];
    }
}
+ (NSString *)keyFor:(NSString *)videoId height:(NSInteger)height {
    return [NSString stringWithFormat:@"%@#%ld", videoId, (long)height];
}
+ (YTDownloadItem *)itemFor:(NSString *)videoId height:(NSInteger)height {
    if ([videoId length] == 0) {
        return nil;
    }
    @synchronized ([YTDownloads class]) {
        for (YTDownloadItem *item in [self stored]) {
            if ([item.videoId isEqualToString:videoId] && item.height == height) {
                return item;
            }
        }
    }
    return nil;
}
+ (NSArray *)videos {
    NSMutableArray *one = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    @synchronized ([YTDownloads class]) {
        for (YTDownloadItem *item in [self stored]) {
            if ([seen containsObject:item.videoId]) {
                continue;
            }
            [seen addObject:item.videoId];
            YTDownloadItem *best = nil;
            for (YTDownloadItem *other in [self itemsFor:item.videoId]) {
                if (best == nil) { best = other; continue; }
                if (other.complete != best.complete) {
                    if (other.complete) { best = other; }
                    continue;
                }
                if (best.complete) {
                    if (other.height > best.height) { best = other; }
                } else if ([other progress] > [best progress]) {
                    best = other;
                }
            }
            if (best != nil) { [one addObject:best]; }
        }
    }
    return one;
}
+ (long long)bytesFor:(NSString *)videoId {
    long long sum = 0;
    for (YTDownloadItem *one in [self itemsFor:videoId]) {
        sum += one.gotBytes;
    }
    return sum;
}
+ (NSArray *)itemsFor:(NSString *)videoId {
    NSMutableArray *found = [NSMutableArray array];
    if ([videoId length] == 0) {
        return found;
    }
    @synchronized ([YTDownloads class]) {
        for (YTDownloadItem *item in [self stored]) {
            if ([item.videoId isEqualToString:videoId]) {
                [found addObject:item];
            }
        }
    }
    [found sortUsingComparator:^NSComparisonResult(YTDownloadItem *a, YTDownloadItem *b) {
        if (a.height < b.height) { return NSOrderedAscending; }
        if (a.height > b.height) { return NSOrderedDescending; }
        return NSOrderedSame;
    }];
    return found;
}
+ (BOOL)haveAny:(NSString *)videoId {
    return [[self itemsFor:videoId] count] > 0;
}
+ (BOOL)isBusy:(NSString *)videoId height:(NSInteger)height {
    @synchronized ([YTDownloads class]) {
        return [YTBusyKeys containsObject:[self keyFor:videoId height:height]];
    }
}
+ (BOOL)isBusyAny:(NSString *)videoId {
    @synchronized ([YTDownloads class]) {
        NSString *mark = [videoId stringByAppendingString:@"#"];
        for (NSString *key in YTBusyKeys) {
            if ([key hasPrefix:mark]) {
                return YES;
            }
        }
        return NO;
    }
}
+ (void)announce {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:YTDownloadsChangedNotification object:nil];
    });
}
#pragma mark Превью
+ (void)keepThumbnail:(NSString *)videoId url:(NSString *)url {
    if ([videoId length] == 0 || [url length] == 0) {
        return;
    }
    YTDownloadItem *item = [[self itemsFor:videoId] firstObject];
    NSString *path = item != nil
        ? [item thumbnailPath]
        : [[self thumbsFolder] stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@.jpg", videoId]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return;
    }
    NSMutableURLRequest *request = YTRequest(url, NSURLRequestUseProtocolCachePolicy, 20.0);
    if (request == nil) {
        return;
    }
    YTHttpResponse *response = [YTHttp send:request bodyLimit:2 * 1024 * 1024];
    if (![response isSuccessful] || [response.body length] == 0) {
        NSLog(@"[YouTube/Скачано] Превью %@ не забралось", videoId);
        return;
    }
    [response.body writeToFile:path atomically:YES];
    [self announce];
}
#pragma mark Загрузка
+ (NSArray *)offeredHeights {
    return [NSArray arrayWithObjects:
        [NSNumber numberWithInteger:0],
        [NSNumber numberWithInteger:144],
        [NSNumber numberWithInteger:240],
        [NSNumber numberWithInteger:360],
        [NSNumber numberWithInteger:480],
        [NSNumber numberWithInteger:720],
        [NSNumber numberWithInteger:1080], nil];
}
+ (void)askHeightsFor:(NSString *)videoId
                 done:(void (^)(NSArray *heights))done {
    if ([videoId length] == 0 || done == nil) {
        return;
    }
    [self ensureQueue];
    dispatch_async(YTDownloadQueue, ^{
        NSDictionary *player = [YTApi androidVrPlayerResponse:videoId];
        NSArray *formats = [YTStreams formatsFrom:player];
        if ([formats count] == 0) {
            player = [YTApi playerResponse:videoId];
            formats = [YTStreams formatsFrom:player];
        }
        NSMutableArray *heights = [NSMutableArray array];
        if ([[YTStreams progressiveUrlIn:player] length] > 0) {
            [heights addObject:[NSNumber numberWithInteger:0]];
        }
        [heights addObjectsFromArray:[YTStreams heightsIn:formats]];
        if ([heights count] == 0) {
            NSDictionary *sabrSide = [YTApi playerResponse:videoId];
            [heights addObjectsFromArray:[YTStreams heightsInResponse:sabrSide]];
            if ([heights count] > 0) {
                NSLog(@"[YouTube/Скачано] У %@ адресов нет — ступени взяты "
                      @"из описаний дорожек, забирать будем подачей", videoId);
            }
        }
        NSLog(@"[YouTube/Скачано] У %@ качеств: %@", videoId,
              [heights componentsJoinedByString:@", "]);
        dispatch_async(dispatch_get_main_queue(), ^{
            done(heights);
        });
    });
}
+ (NSString *)titleForHeight:(NSInteger)height {
    if (height <= 0) {
        return YTLoc(@"Готовое (360p)");
    }
    return [NSString stringWithFormat:@"%ldp", (long)height];
}
+ (void)start:(NSString *)videoId
        title:(NSString *)title
      details:(NSDictionary *)details
         item:(id)videoItem
       height:(NSInteger)height {
    [self start:videoId title:title details:details item:videoItem
         height:height audioTrack:nil];
}
+ (void)askTracksFor:(NSString *)videoId
                done:(void (^)(NSArray *tracks))done {
    if ([videoId length] == 0 || done == nil) {
        return;
    }
    [self ensureQueue];
    dispatch_async(YTDownloadQueue, ^{
        NSDictionary *player = [YTApi androidVrPlayerResponse:videoId];
        NSArray *formats = [YTStreams formatsFrom:player];
        if ([formats count] == 0) {
            player = [YTApi playerResponse:videoId];
            formats = [YTStreams formatsFrom:player];
        }
        NSArray *tracks = [YTStreams audioTracksIn:formats];
        NSString *wanted = [YTStreams trackIdForMode:[YTSettings downloadAudioLanguage]
                                           inFormats:formats];
        if ([wanted length] > 0) {
            NSMutableArray *marked = [NSMutableArray array];
            for (NSDictionary *track in tracks) {
                NSMutableDictionary *copy =
                    [NSMutableDictionary dictionaryWithDictionary:track];
                [copy setObject:[NSNumber numberWithBool:
                    [[track objectForKey:@"id"] isEqualToString:wanted]]
                         forKey:@"default"];
                [marked addObject:copy];
            }
            tracks = marked;
        }
        NSLog(@"[YouTube/Скачано] У %@ звуковых дорожек: %lu", videoId,
              (unsigned long)[tracks count]);
        dispatch_async(dispatch_get_main_queue(), ^{
            done(tracks);
        });
    });
}
+ (void)start:(NSString *)videoId
        title:(NSString *)title
      details:(NSDictionary *)details
         item:(id)videoItem
       height:(NSInteger)height
   audioTrack:(NSString *)trackId {
    if ([videoId length] == 0) {
        return;
    }
    YTDownloadItem *have = [self itemFor:videoId height:height];
    if (have != nil && have.complete) {
        NSLog(@"[YouTube/Скачано] %@ (%ldp) уже скачан", videoId, (long)height);
        return;
    }
    @synchronized ([YTDownloads class]) {
        if (YTBusyKeys == nil) { YTBusyKeys = [NSMutableSet set]; }
        if (YTStopKeys == nil) { YTStopKeys = [NSMutableSet set]; }
        NSString *key = [self keyFor:videoId height:height];
        if ([YTBusyKeys containsObject:key]) {
            NSLog(@"[YouTube/Скачано] %@ уже качается", key);
            return;
        }
        [YTBusyKeys addObject:key];
        [YTStopKeys removeObject:key];
        [self ensureQueue];
    }
    YTDownloadItem *item = have;
    if (item == nil) {
        item = [[YTDownloadItem alloc] init];
        item.videoId = videoId;
        item.height = height;
        item.audioTrack = trackId;
        item.addedAt = [[NSDate date] timeIntervalSince1970];
        @synchronized ([YTDownloads class]) {
            [[self stored] insertObject:item atIndex:0];
        }
    }
    [self describe:item title:title details:details item:videoItem];
    [self save];
    [self announce];
    NSString *key = [self keyFor:videoId height:height];
    dispatch_async(YTDownloadQueue, ^{
        dispatch_semaphore_wait(YTDownloadGate, DISPATCH_TIME_FOREVER);
        [self run:item key:key];
        dispatch_semaphore_signal(YTDownloadGate);
    });
}
+ (void)describe:(YTDownloadItem *)item
           title:(NSString *)title
         details:(NSDictionary *)details
            item:(id)videoItem {
    if ([title length] > 0) { item.title = title; }
    NSString *fromDetails = [details objectForKey:@"title"];
    if ([item.title length] == 0 && [fromDetails length] > 0) {
        item.title = fromDetails;
    }
    NSString *channel = [details objectForKey:@"channelTitle"];
    if ([channel length] > 0) { item.channelTitle = channel; }
    NSString *published = [details objectForKey:@"published"];
    if ([published length] > 0) { item.published = published; }
    NSString *views = [details objectForKey:@"views"];
    if ([views length] > 0) { item.viewCount = views; }
    if ([videoItem isKindOfClass:[YTVideoItem class]]) {
        YTVideoItem *card = videoItem;
        if ([card.thumbnail length] > 0) { item.thumbnailUrl = card.thumbnail; }
        if ([card.duration length] > 0)  { item.duration = card.duration; }
        if ([item.title length] == 0)    { item.title = card.title; }
        if ([item.channelTitle length] == 0) { item.channelTitle = card.channelTitle; }
    }
    if ([item.thumbnailUrl length] == 0) {
        item.thumbnailUrl = [NSString stringWithFormat:
            @"https://i.ytimg.com/vi/%@/hqdefault.jpg", item.videoId];
    }
}
static const long long YTFetchChunk = 8 * 1024 * 1024;
+ (long long)totalIn:(NSDictionary *)headers {
    NSString *range = nil;
    for (NSString *name in headers) {
        if ([name caseInsensitiveCompare:@"Content-Range"] == NSOrderedSame) {
            range = [headers objectForKey:name];
            break;
        }
    }
    NSRange slash = [range rangeOfString:@"/" options:NSBackwardsSearch];
    if (slash.location == NSNotFound) {
        return 0;
    }
    return [[range substringFromIndex:slash.location + 1] longLongValue];
}
+ (BOOL)fetch:(NSString *)url
           to:(NSString *)path
      onTotal:(void (^)(long long total))onTotal
      onChunk:(BOOL (^)(long long added))onChunk {
    if ([url length] == 0) {
        return NO;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    if (![files fileExistsAtPath:path]) {
        [files createFileAtPath:path contents:nil attributes:nil];
    }
    __block long long total = 0;
    NSTimeInterval began = [NSDate timeIntervalSinceReferenceDate];
    long long startedAt =
        (long long)[[files attributesOfItemAtPath:path error:NULL] fileSize];
    while (YES) {
        long long already =
            (long long)[[files attributesOfItemAtPath:path error:NULL] fileSize];
        if (total > 0 && already >= total) {
            break;
        }
        NSMutableURLRequest *request =
            YTRequest(url, NSURLRequestReloadIgnoringLocalCacheData, 60.0);
        if (request == nil) {
            return NO;
        }
        [request setValue:[YTApi mediaUserAgent] forHTTPHeaderField:@"User-Agent"];
        long long last = already + YTFetchChunk - 1;
        if (total > 0 && last > total - 1) { last = total - 1; }
        [request setValue:[NSString stringWithFormat:@"bytes=%lld-%lld",
                           already, last]
       forHTTPHeaderField:@"Range"];
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        if (handle == nil) {
            return NO;
        }
        [handle seekToEndOfFile];
        __block BOOL torn = NO;
        __block long long got = 0;
        [YTHttp stream:request onHeaders:^(YTHttpResponse *head) {
            if (total > 0) {
                return;
            }
            total = [self totalIn:head.headers];
            if (total <= 0 && head.expectedLength > 0) {
                total = already + head.expectedLength;
            }
            if (total > 0 && onTotal != nil) {
                onTotal(total);
            }
        } onChunk:^BOOL(NSData *piece) {
            @try {
                [handle writeData:piece];
            } @catch (NSException *trouble) {
                NSLog(@"[YouTube/Скачано] Запись не удалась — %@", [trouble reason]);
                torn = YES;
                return NO;
            }
            got += (long long)[piece length];
            if (onChunk != nil && !onChunk((long long)[piece length])) {
                torn = YES;
                return NO;
            }
            return YES;
        }];
        [handle closeFile];
        if (torn) {
            return NO;
        }
        if (got == 0) {
            break;
        }
    }
    long long moved =
        (long long)[[files attributesOfItemAtPath:path error:NULL] fileSize] - startedAt;
    NSTimeInterval spent = [NSDate timeIntervalSinceReferenceDate] - began;
    if (spent > 0.5 && moved > 0) {
        NSLog(@"[YouTube/Скачано] %@: %@ за %.0f с — %.1f МБ/с",
              [path lastPathComponent], [self sizeText:moved], spent,
              (double)moved / 1048576.0 / spent);
    }
    return YES;
}
+ (BOOL)stopping:(NSString *)key {
    @synchronized ([YTDownloads class]) {
        return [YTStopKeys containsObject:key];
    }
}
+ (YTFormat *)videoNear:(NSInteger)height in:(NSArray *)formats {
    YTFormat *best = nil;
    NSInteger bestGap = 0;
    for (YTFormat *one in formats) {
        if (!one.hasVideo || one.hasAudio || [one.url length] == 0) {
            continue;
        }
        if (![one isH264]) {
            continue;
        }
        NSInteger gap = [one qualityTier] - height;
        if (gap < 0) { gap = -gap; }
        if (best == nil || gap < bestGap) {
            best = one;
            bestGap = gap;
        }
    }
    return best;
}
+ (void)run:(YTDownloadItem *)item key:(NSString *)key {
    NSString *videoId = item.videoId;
    [self keepThumbnail:videoId url:item.thumbnailUrl];
    NSDictionary *player = [YTApi androidVrPlayerResponse:videoId];
    if ([[YTStreams formatsFrom:player] count] == 0) {
        NSLog(@"[YouTube/Скачано] У ANDROID_VR пусто — спросим обычным путём");
        player = [YTApi playerResponse:videoId];
    }
    if (item.duration == nil) {
        NSTimeInterval length = [YTStreams lengthIn:player];
        if (length > 0) {
            item.duration = [NSString stringWithFormat:@"%ld:%02ld",
                (long)(length / 60), (long)((long)length % 60)];
        }
    }
    BOOL ok;
    if (item.height <= 0) {
        ok = [self runReady:item key:key player:player];
    } else if ([[YTStreams formatsFrom:player] count] > 0) {
        ok = [self runTracks:item key:key player:player];
    } else {
        ok = [self runSabr:item key:key player:player];
    }
    if (ok && ![self looksWhole:[item filePath]]) {
        NSLog(@"[YouTube/Скачано] %@ (%ldp) собрался битым — убираем",
              videoId, (long)item.height);
        [[NSFileManager defaultManager] removeItemAtPath:[item filePath] error:NULL];
        ok = NO;
    }
    item.complete = ok;
    [self save];
    [self finish:key];
}
+ (BOOL)runReady:(YTDownloadItem *)item
             key:(NSString *)key
          player:(NSDictionary *)player {
    NSString *url = [YTStreams progressiveUrlIn:player];
    if ([url length] == 0) {
        NSLog(@"[YouTube/Скачано] У %@ нет склеенного потока", item.videoId);
        return NO;
    }
    __block NSTimeInterval told = 0;
    item.gotBytes = (long long)[[[NSFileManager defaultManager]
        attributesOfItemAtPath:[item filePath] error:NULL] fileSize];
    BOOL whole = [self fetch:url to:[item filePath] onTotal:^(long long total) {
        item.totalBytes = total;
    } onChunk:^BOOL(long long added) {
        if ([self stopping:key]) {
            return NO;
        }
        item.gotBytes += added;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - told >= YTDownloadTick) {
            told = now;
            [self announce];
        }
        return YES;
    }];
    whole = whole && item.totalBytes > 0 && item.gotBytes >= item.totalBytes;
    NSLog(@"[YouTube/Скачано] %@ готовым потоком: %@ (%lld из %lld)",
          item.videoId, whole ? @"готов" : @"не дошёл",
          item.gotBytes, item.totalBytes);
    return whole;
}
+ (BOOL)runTracks:(YTDownloadItem *)item
              key:(NSString *)key
           player:(NSDictionary *)player {
    NSArray *formats = [YTStreams formatsFrom:player];
    YTFormat *video = [self videoNear:item.height in:formats];
    NSString *track = [item.audioTrack length] > 0 ? item.audioTrack
        : [YTStreams trackIdForMode:[YTSettings downloadAudioLanguage]
                          inFormats:formats];
    YTFormat *audio = [YTStreams chooseAudio:formats preferredTrack:track];
    if (audio != nil && [audio.audioTrackName length] > 0) {
        NSLog(@"[YouTube/Скачано] %@: дорожка «%@»%@", item.videoId,
              audio.audioTrackName,
              [item.audioTrack length] > 0 ? @" (выбрана вручную)" : @"");
    }
    if (video == nil) {
        NSLog(@"[YouTube/Скачано] У %@ нет раздельных дорожек", item.videoId);
        return NO;
    }
    NSInteger got = [video qualityTier];
    if (got != item.height) {
        NSLog(@"[YouTube/Скачано] %ldp у %@ нет — берём ближайшее %ldp",
              (long)item.height, item.videoId, (long)got);
    }
    if (got != item.height) {
        YTDownloadItem *twin = [self itemFor:item.videoId height:got];
        item.height = got;
        if (twin != nil && twin != item) {
            NSLog(@"[YouTube/Скачано] %ldp у %@ уже заведено — не двоим",
                  (long)got, item.videoId);
            @synchronized ([YTDownloads class]) {
                [YTItems removeObject:item];
            }
            item = twin;
        }
    }
    NSString *videoPath = [[item filePath] stringByAppendingString:@".v"];
    NSString *audioPath = [[item filePath] stringByAppendingString:@".a"];
    NSFileManager *files = [NSFileManager defaultManager];
    __block long long videoTotal = video.contentLength;
    __block long long audioTotal = audio != nil ? audio.contentLength : 0;
    __block NSTimeInterval told = 0;
    long long onDisk =
        (long long)[[files attributesOfItemAtPath:videoPath error:NULL] fileSize] +
        (long long)[[files attributesOfItemAtPath:audioPath error:NULL] fileSize];
    item.gotBytes = onDisk;
    BOOL (^tick)(long long) = ^BOOL(long long added) {
        if ([self stopping:key]) {
            return NO;
        }
        item.gotBytes += added;
        item.totalBytes = videoTotal + audioTotal;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - told >= YTDownloadTick) {
            told = now;
            [self announce];
        }
        return YES;
    };
    if (![self fetch:video.url to:videoPath onTotal:^(long long total) {
        videoTotal = total;
    } onChunk:tick]) {
        return NO;
    }
    if (audio != nil) {
        if (![self fetch:audio.url to:audioPath onTotal:^(long long total) {
            audioTotal = total;
        } onChunk:tick]) {
            return NO;
        }
    }
    long long haveVideo =
        (long long)[[files attributesOfItemAtPath:videoPath error:NULL] fileSize];
    if (videoTotal > 0 && haveVideo < videoTotal) {
        NSLog(@"[YouTube/Скачано] %@: видео не дошло (%lld из %lld)",
              item.videoId, haveVideo, videoTotal);
        return NO;
    }
    return [self assemble:item
                      key:key
                    video:videoPath
                    audio:(audio != nil ? audioPath : nil)];
}
+ (BOOL)runSabr:(YTDownloadItem *)item
            key:(NSString *)key
         player:(NSDictionary *)player {
    NSString *track = [item.audioTrack length] > 0 ? item.audioTrack
        : [YTStreams trackIdForMode:[YTSettings downloadAudioLanguage]
                                 in:[YTStreams rawFormatsIn:player]];
    if ([track length] > 0) {
        NSLog(@"[YouTube/Скачано] %@: дорожка %@%@", item.videoId, track,
              [item.audioTrack length] > 0 ? @" (выбрана вручную)" : @"");
    }
    YTSabr *sabr = [YTStreams detachedSabrFor:player
                                    maxHeight:item.height
                                   audioTrack:track];
    if (sabr == nil || [[sabr videoInit] length] == 0) {
        NSLog(@"[YouTube/Скачано] %@: подача не поднялась — забирать нечем",
              item.videoId);
        return NO;
    }
    NSTimeInterval length = [sabr duration];
    if (length <= 0) {
        length = [YTStreams lengthIn:player];
    }
    if (length <= 0) {
        NSLog(@"[YouTube/Скачано] %@: подача не назвала длительности — "
              @"неизвестно, когда останавливаться", item.videoId);
        return NO;
    }
    NSData *audioInit = [sabr audioInit];
    NSString *videoPath = [[item filePath] stringByAppendingString:@".v"];
    NSString *audioPath = [[item filePath] stringByAppendingString:@".a"];
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:videoPath error:NULL];
    [files removeItemAtPath:audioPath error:NULL];
    [files createFileAtPath:videoPath contents:[sabr videoInit] attributes:nil];
    if ([audioInit length] > 0) {
        [files createFileAtPath:audioPath contents:audioInit attributes:nil];
    }
    NSFileHandle *videoFile = [NSFileHandle fileHandleForWritingAtPath:videoPath];
    NSFileHandle *audioFile = ([audioInit length] > 0)
        ? [NSFileHandle fileHandleForWritingAtPath:audioPath]
        : nil;
    if (videoFile == nil) {
        NSLog(@"[YouTube/Скачано] %@: некуда писать дорожку", item.videoId);
        return NO;
    }
    [videoFile seekToEndOfFile];
    [audioFile seekToEndOfFile];
    item.gotBytes = (long long)[[sabr videoInit] length] + (long long)[audioInit length];
    item.totalBytes = 0;
    NSInteger lastVideo = -1;
    NSInteger lastAudio = -1;
    NSTimeInterval videoEnd = 0;
    NSTimeInterval audioEnd = 0;
    NSInteger idle = 0;
    NSTimeInterval told = 0;
    BOOL stopped = NO;
    while (YES) {
        if ([self stopping:key]) {
            stopped = YES;
            break;
        }
        BOOL wrote = NO;
        for (NSNumber *number in [sabr videoSequences]) {
            NSInteger sequence = [number integerValue];
            if (sequence <= lastVideo) {
                continue;
            }
            if (lastVideo >= 0 && sequence != lastVideo + 1) {
                break;
            }
            NSData *chunk = [sabr videoSegment:sequence];
            if ([chunk length] == 0) {
                break;
            }
            [videoFile writeData:chunk];
            lastVideo = sequence;
            videoEnd = [sabr videoSegmentStart:sequence]
                     + [sabr videoSegmentDuration:sequence];
            item.gotBytes += (long long)[chunk length];
            wrote = YES;
        }
        for (NSNumber *number in [sabr audioSequences]) {
            if (audioFile == nil) {
                break;
            }
            NSInteger sequence = [number integerValue];
            if (sequence <= lastAudio) {
                continue;
            }
            if (lastAudio >= 0 && sequence != lastAudio + 1) {
                break;
            }
            NSData *chunk = [sabr audioSegment:sequence];
            if ([chunk length] == 0) {
                break;
            }
            [audioFile writeData:chunk];
            lastAudio = sequence;
            audioEnd = [sabr audioSegmentStart:sequence]
                     + [sabr audioSegmentDuration:sequence];
            item.gotBytes += (long long)[chunk length];
            wrote = YES;
        }
        if (wrote) {
            idle = 0;
            [sabr forgetBefore:MIN(videoEnd, audioFile != nil ? audioEnd : videoEnd)];
            if (videoEnd > 1.0) {
                item.totalBytes =
                    (long long)((double)item.gotBytes * length / videoEnd);
            }
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - told >= YTDownloadTick) {
                told = now;
                [self announce];
            }
        }
        BOOL videoDone = videoEnd >= length - 0.5;
        BOOL audioDone = (audioFile == nil) || (audioEnd >= length - 0.5);
        if (videoDone && audioDone) {
            break;
        }
        NSTimeInterval from = (audioFile != nil) ? MIN(videoEnd, audioEnd) : videoEnd;
        if ([sabr requestMoreFrom:from] || wrote) {
            continue;
        }
        if ([sabr needsReload] && [YTStreams renewSabr:sabr]) {
            continue;
        }
        idle++;
        if (idle >= 6) {
            NSLog(@"[YouTube/Скачано] %@: подача смолкла на %.0f с из %.0f",
                  item.videoId, videoEnd, length);
            break;
        }
        [NSThread sleepForTimeInterval:MAX(0.25, [sabr backoff])];
    }
    [videoFile closeFile];
    [audioFile closeFile];
    if (stopped) {
        return NO;
    }
    if (videoEnd < length - 1.0) {
        NSLog(@"[YouTube/Скачано] %@: подачей набрано %.0f с из %.0f — "
              @"недобор, не склеиваем", item.videoId, videoEnd, length);
        return NO;
    }
    NSLog(@"[YouTube/Скачано] %@: подача отдала %.0f с, фрагментов %ld",
          item.videoId, videoEnd, (long)(lastVideo + 1));
    return [self assemble:item
                      key:key
                    video:videoPath
                    audio:(audioFile != nil ? audioPath : nil)];
}
+ (BOOL)assemble:(YTDownloadItem *)item
             key:(NSString *)key
           video:(NSString *)videoPath
           audio:(NSString *)audioPath {
    NSFileManager *files = [NSFileManager defaultManager];
    NSLog(@"[YouTube/Скачано] %@: дорожки на месте, собираем %ldp",
          item.videoId, (long)item.height);
    item.muxing = YES;
    [self announce];
    __block NSTimeInterval told = 0;
    BOOL built = [YTMp4Writer writeTo:[item filePath]
                            videoPath:videoPath
                            audioPath:audioPath
                             progress:^BOOL(float part) {
        if ([self stopping:key]) {
            return NO;
        }
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - told >= YTDownloadTick) {
            told = now;
            [self announce];
        }
        return YES;
    }];
    item.muxing = NO;
    if (!built) {
        return NO;
    }
    [files removeItemAtPath:videoPath error:NULL];
    if (audioPath != nil) {
        [files removeItemAtPath:audioPath error:NULL];
    }
    item.gotBytes = (long long)[[files attributesOfItemAtPath:[item filePath]
                                                        error:NULL] fileSize];
    item.totalBytes = item.gotBytes;
    return YES;
}
+ (void)finish:(NSString *)key {
    @synchronized ([YTDownloads class]) {
        [YTBusyKeys removeObject:key];
        [YTStopKeys removeObject:key];
    }
    [self announce];
}
+ (void)stop:(NSString *)videoId height:(NSInteger)height {
    @synchronized ([YTDownloads class]) {
        NSString *key = [self keyFor:videoId height:height];
        if ([YTBusyKeys containsObject:key]) {
            if (YTStopKeys == nil) { YTStopKeys = [NSMutableSet set]; }
            [YTStopKeys addObject:key];
        }
    }
}
+ (void)remove:(NSString *)videoId height:(NSInteger)height {
    [self stop:videoId height:height];
    YTDownloadItem *item = [self itemFor:videoId height:height];
    if (item == nil) {
        return;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:[item filePath] error:NULL];
    [files removeItemAtPath:[[item filePath] stringByAppendingString:@".v"] error:NULL];
    [files removeItemAtPath:[[item filePath] stringByAppendingString:@".a"] error:NULL];
    if ([[self itemsFor:videoId] count] <= 1) {
        [files removeItemAtPath:[item thumbnailPath] error:NULL];
    }
    @synchronized ([YTDownloads class]) {
        [YTItems removeObject:item];
    }
    [self save];
    [self announce];
    NSLog(@"[YouTube/Скачано] %@ убран", videoId);
}
#pragma mark Мелочи
+ (BOOL)looksWhole:(NSString *)path {
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
    if (file == nil) {
        return NO;
    }
    uint64_t length = (uint64_t)[[[NSFileManager defaultManager]
        attributesOfItemAtPath:path error:NULL] fileSize];
    uint64_t position = 0;
    BOOL sawMoov = NO;
    while (position + 8 <= length) {
        @try {
            [file seekToFileOffset:position];
        } @catch (NSException *trouble) {
            break;
        }
        NSData *head = [file readDataOfLength:8];
        if ([head length] < 8) {
            break;
        }
        const uint8_t *bytes = [head bytes];
        uint64_t size = ((uint64_t)bytes[0] << 24) | ((uint64_t)bytes[1] << 16) |
                        ((uint64_t)bytes[2] << 8) | (uint64_t)bytes[3];
        char tag[5];
        memcpy(tag, bytes + 4, 4);
        tag[4] = 0;
        if (size == 1) {
            NSData *large = [file readDataOfLength:8];
            if ([large length] < 8) {
                break;
            }
            const uint8_t *big = [large bytes];
            size = 0;
            for (int i = 0; i < 8; i++) { size = (size << 8) | big[i]; }
        }
        if (size < 8) {
            break;
        }
        if (strcmp(tag, "moov") == 0) { sawMoov = YES; }
        position += size;
    }
    [file closeFile];
    return sawMoov && position == length && length > 0;
}
+ (NSString *)sizeText:(long long)bytes {
    if (bytes <= 0) {
        return @"—";
    }
    double value = (double)bytes;
    if (value < 1024) {
        return YTLocF(@"%.0f Б", value);
    }
    value /= 1024;
    if (value < 1024) {
        return YTLocF(@"%.0f КБ", value);
    }
    value /= 1024;
    if (value < 1024) {
        return YTLocF(@"%.1f МБ", value);
    }
    return YTLocF(@"%.2f ГБ", value / 1024);
}
@end
