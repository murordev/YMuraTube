#import "YTSabr.h"
#import <UIKit/UIKit.h>
#import "YTApi.h"
#import "YTStreams.h"
#import "YTHttp.h"
#import "YTNSig.h"
#import "YTProto.h"
#import "YTUmp.h"
#import "YTMp4.h"
#import "YTPlaybackStats.h"
#import "YTUtil.h"
@implementation YTSabrFormat
@synthesize itag = _itag;
@synthesize lastModified = _lastModified;
@synthesize xtags = _xtags;
+ (YTSabrFormat *)formatWithItag:(NSInteger)itag lastModified:(uint64_t)lastModified {
    YTSabrFormat *format = [[YTSabrFormat alloc] init];
    format.itag = itag;
    format.lastModified = lastModified;
    return format;
}
@end
@interface YTSabrHeader : NSObject
@property (nonatomic, assign) NSUInteger headerId;
@property (nonatomic, assign) NSInteger itag;
@property (nonatomic, assign) uint64_t lastModified;
@property (nonatomic, assign) BOOL isInit;
@property (nonatomic, assign) NSInteger sequence;
@property (nonatomic, assign) int64_t startMs;
@property (nonatomic, assign) int64_t durationMs;
@property (nonatomic, assign) uint64_t contentLength;
@end
@implementation YTSabrHeader
@synthesize headerId = _headerId;
@synthesize itag = _itag;
@synthesize lastModified = _lastModified;
@synthesize isInit = _isInit;
@synthesize sequence = _sequence;
@synthesize startMs = _startMs;
@synthesize durationMs = _durationMs;
@synthesize contentLength = _contentLength;
@end
@implementation YTSabr {
    NSString *_url;
    NSData *_config;
    NSString *_videoId;
    NSString *_poToken;
    NSInteger _requestNumber;
    NSTimeInterval _sessionFrom;
    NSTimeInterval _lastMediaAt;
    volatile int32_t _lastByteSecond;
    BOOL _ackResumePoint;
    NSTimeInterval _policySaidAt;
    int64_t _lastWatchedMs;
    NSTimeInterval _runsSaidAt;
    BOOL _toldFormats;
    BOOL _fixed;
    BOOL _needsReload;
    BOOL _redirected;
    NSInteger _failures;
    NSInteger _liveSeenSeq;
    int64_t _liveSeenMs;
    NSMutableDictionary *_unknownSeen;
    NSUInteger _delivered;
    NSUInteger _received;
    NSTimeInterval _lastDeliveryAt;
    BOOL _prefilling;
    NSTimeInterval _liveStartHint;
    NSTimeInterval _liveSkippedTo;
    NSTimeInterval _liveSeekSeconds;
    NSTimeInterval _liveSeekSeenAt;
    int64_t _liveHeadSequence;
    NSTimeInterval _liveResumeAt;
    BOOL _askLiveNow;
    NSTimeInterval _liveResumeSaidAt;
    NSTimeInterval _liveResumeDumpAt;
    NSTimeInterval _liveRefusedSince;
    NSArray *_preferredVideo;
    NSTimeInterval _rotatedAt;
    NSTimeInterval _liveHeadSaidAt;
    NSTimeInterval _formatInitSaidAt;
    NSTimeInterval _requestSaidAt;
    NSString *_reloadToken;
    YTSabrFormat *_gotVideo;
    YTSabrFormat *_gotAudio;
    NSInteger _firstVideoSeq;
    NSInteger _firstAudioSeq;
    NSInteger _lastVideoSeq;
    NSInteger _lastAudioSeq;
    int64_t _rangeStartMs;
    int64_t _videoFilledMs;
    int64_t _audioFilledMs;
    NSData *_playbackCookie;
    int64_t _backoffMs;
    YTSabrFormat *_video;
    YTSabrFormat *_audio;
    NSArray *_allVideo;
    NSArray *_allAudio;
    NSData *_videoInit;
    NSData *_audioInit;
    YTTrackInit *_videoInitParsed;
    YTTrackInit *_audioInitParsed;
    NSData *_videoInitParsedFrom;
    NSData *_audioInitParsedFrom;
    NSInteger _videoInitItag;
    NSInteger _audioInitItag;
    NSMutableDictionary *_videoInits;
    NSMutableDictionary *_videoItags;
    NSMutableSet *_claimedVideo;
    NSMutableSet *_claimedAudio;
    NSMutableDictionary *_videoSegments;
    NSMutableDictionary *_audioSegments;
    NSMutableDictionary *_videoTimes;
    NSMutableDictionary *_audioTimes;
    NSInteger _videoSegmentCount;
    NSInteger _playingItag;
    NSInteger _wantedHeight;
    YTSabrFormat *_pinnedVideo;
    NSString *_capsSaid;
    BOOL _refusedNoVideo;
    BOOL _softenedPin;
    BOOL _hardPin;
    BOOL _trackChanged;
    NSInteger _deliveredItag;
    NSInteger _pinRefusals;
    BOOL _pinRefusalTold;
    NSTimeInterval _duration;
    NSMutableDictionary *_openHeaders;
    NSMutableDictionary *_openBodies;
    NSMutableString *_seen;
}
@synthesize liveMode = _liveMode;
@synthesize portraitFrame = _portraitFrame;
@synthesize liveStartSeconds = _liveStartSeconds;
static const int64_t YTLiveNow = 9007199254740991LL;
enum { YTLiveCushion = 120 };
@synthesize liveHeadSeconds = _liveHeadSeconds;
- (id)initWithUrl:(NSString *)abrUrl
           config:(NSData *)config
          videoId:(NSString *)videoId
          poToken:(NSString *)poToken {
    self = [super init];
    if (self != nil) {
        _url = [abrUrl copy];
        _config = config;
        _videoId = [videoId copy];
        _poToken = [poToken copy];
        _sessionFrom = [NSDate timeIntervalSinceReferenceDate];
        _claimedVideo = [[NSMutableSet alloc] init];
        _claimedAudio = [[NSMutableSet alloc] init];
        _videoSegments = [[NSMutableDictionary alloc] init];
        _audioSegments = [[NSMutableDictionary alloc] init];
        _videoTimes = [[NSMutableDictionary alloc] init];
        _audioTimes = [[NSMutableDictionary alloc] init];
        _openHeaders = [[NSMutableDictionary alloc] init];
        _openBodies = [[NSMutableDictionary alloc] init];
        _seen = [[NSMutableString alloc] init];
    }
    return self;
}
- (void)adoptLiveProgressFrom:(YTSabr *)other {
    if (other == nil || !_liveMode || !other->_liveMode) {
        return;
    }
    NSDictionary *videoTimes;
    NSDictionary *audioTimes;
    NSArray *videoKeys;
    NSArray *audioKeys;
    @synchronized (other) {
        videoTimes = [NSDictionary dictionaryWithDictionary:other->_videoTimes];
        audioTimes = [NSDictionary dictionaryWithDictionary:other->_audioTimes];
        videoKeys = [other->_videoSegments allKeys];
        audioKeys = [other->_audioSegments allKeys];
    }
    [_videoTimes addEntriesFromDictionary:videoTimes];
    [_audioTimes addEntriesFromDictionary:audioTimes];
    [_claimedVideo addObjectsFromArray:videoKeys];
    [_claimedAudio addObjectsFromArray:audioKeys];
    _liveSeenSeq = other->_liveSeenSeq;
    _liveSeenMs = other->_liveSeenMs;
    NSArray *keys = [[_videoSegments allKeys]
        sortedArrayUsingSelector:@selector(compare:)];
    NSInteger oldest = [keys count] > 0 ? [[keys objectAtIndex:0] integerValue] : 0;
    if (oldest > 0 && (_liveSeenSeq < oldest - 2000 || _liveSeenSeq > oldest)) {
        _liveSeenSeq = oldest;
        _liveSeenMs = (int64_t)([self timeIn:_videoTimes
                                    sequence:oldest part:0] * 1000.0);
    }
    _firstVideoSeq = other->_firstVideoSeq;
    _firstAudioSeq = other->_firstAudioSeq;
    _lastVideoSeq = other->_lastVideoSeq;
    _lastAudioSeq = other->_lastAudioSeq;
    _gotVideo = other->_gotVideo;
    _gotAudio = other->_gotAudio;
    NSLog(@"[YouTube/Подача] Эфир: свежая подача переняла отчёт — "
          @"куски %ld…%ld, начало перечня №%ld",
          (long)_firstVideoSeq, (long)_lastVideoSeq, (long)_liveSeenSeq);
}
- (void)adoptUrl:(NSString *)abrUrl config:(NSData *)config {
    if ([abrUrl length] == 0 || [config length] == 0) {
        return;
    }
    _url = [abrUrl copy];
    _config = config;
    _fixed = NO;
    _failures = 0;
    _playbackCookie = nil;
    _needsReload = NO;
    _reloadToken = nil;
}
- (BOOL)needsReload {
    return _needsReload;
}
- (NSString *)videoId {
    return _videoId;
}
- (NSInteger)playingItag {
    return _playingItag;
}
- (NSInteger)deliveredVideoItag {
    return _deliveredItag;
}
- (NSInteger)audioItag {
    return _audioInitItag;
}
- (NSInteger)requests {
    return _requestNumber;
}
- (void)pinVideo:(YTSabrFormat *)format hard:(BOOL)hard {
    if (format == nil) {
        return;
    }
    _pinnedVideo = format;
    _toldFormats = NO;
    _hardPin = hard;
    NSInteger frames = [YTStreams framesForItag:format.itag];
    NSLog(@"[YouTube/Подача] Дорожка закреплена: itag %ld (%ldp%@), %@",
          (long)format.itag, (long)format.height,
          frames > 0 ? [NSString stringWithFormat:@", %ld кадр/с", (long)frames] : @"",
          hard ? @"выбор человека — менять нельзя" : @"сама, до конца ролика");
}
- (NSInteger)pinnedVideoItag {
    return _pinnedVideo != nil ? _pinnedVideo.itag : 0;
}
- (BOOL)takeVideoTrackChanged {
    BOOL changed = _trackChanged;
    _trackChanged = NO;
    return changed;
}
- (BOOL)stepDownVideo {
    if (_hardPin) {
        return NO;
    }
    int32_t lastByte = _lastByteSecond;
    int32_t second = (int32_t)[NSDate timeIntervalSinceReferenceDate];
    if (lastByte > 0 && second - lastByte >= 8) {
        NSLog(@"[YouTube/Подача] Не спускаемся: сеть молчит %ld с — дело не в качестве",
              (long)(second - lastByte));
        return NO;
    }
    NSInteger now = _pinnedVideo != nil ? _pinnedVideo.height : 0;
    if (now <= 0) {
        return NO;
    }
    YTSabrFormat *below = nil;
    for (YTSabrFormat *format in _allVideo) {
        if (format.height <= 0 || format.height >= now) {
            continue;
        }
        if (below == nil || format.height > below.height) {
            below = format;
        }
    }
    if (below == nil) {
        return NO;
    }
    NSLog(@"[YouTube/Подача] Спускаемся сами: %ldp вместо %ldp — набор "
          @"не поспевает", (long)below.height, (long)now);
    _pinnedVideo = below;
    _toldFormats = NO;
    return YES;
}
- (void)setWantedHeight:(NSInteger)height {
    _wantedHeight = height;
}
- (NSInteger)tierForScreen:(NSInteger)edge {
    NSInteger tiers[] = { 144, 240, 360, 480, 720, 1080 };
    NSUInteger count = sizeof(tiers) / sizeof(tiers[0]);
    NSInteger best = tiers[count - 1];
    NSInteger closest = NSIntegerMax;
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger distance = labs((long)(tiers[i] - edge));
        if (distance < closest) {
            closest = distance;
            best = tiers[i];
        }
    }
    return best;
}
- (void)setAvailableVideo:(NSArray *)video audio:(NSArray *)audio {
    _allVideo = video;
    _allAudio = audio;
    _preferredVideo = video;
    _rotatedAt = 0;
}
- (void)preferNeighbourRung {
    if (!_liveMode || [_allVideo count] < 2) {
        return;
    }
    NSInteger current = _deliveredItag > 0
        ? _deliveredItag
        : (_pinnedVideo != nil ? _pinnedVideo.itag : 0);
    YTSabrFormat *now = nil;
    for (YTSabrFormat *format in _allVideo) {
        if (format.itag == current) {
            now = format;
        }
    }
    if (now == nil) {
        now = [_allVideo objectAtIndex:0];
    }
    YTSabrFormat *below = nil;
    for (YTSabrFormat *format in _allVideo) {
        if (format.height > 0 && format.height < now.height
            && (below == nil || format.height > below.height)) {
            below = format;
        }
    }
    if (below == nil) {
        _allVideo = _preferredVideo;
        _pinnedVideo = [_preferredVideo objectAtIndex:0];
        _rotatedAt = [NSDate timeIntervalSinceReferenceDate];
        NSLog(@"[YouTube/Подача] Эфир: ступени кончились — снова с %ldp",
              (long)_pinnedVideo.height);
        return;
    }
    NSMutableArray *order = [_allVideo mutableCopy];
    [order removeObject:below];
    [order insertObject:below atIndex:0];
    _allVideo = order;
    _pinnedVideo = below;
    _toldFormats = NO;
    _rotatedAt = [NSDate timeIntervalSinceReferenceDate];
    NSLog(@"[YouTube/Подача] Эфир: у %ldp дыра — просим %ldp",
          (long)now.height, (long)below.height);
}
- (void)restorePreferredRung {
    if (_rotatedAt <= 0 || _preferredVideo == nil) {
        return;
    }
    if ([NSDate timeIntervalSinceReferenceDate] - _rotatedAt < 60.0) {
        return;
    }
    _allVideo = _preferredVideo;
    _pinnedVideo = [_preferredVideo objectAtIndex:0];
    _rotatedAt = 0;
    NSLog(@"[YouTube/Подача] Эфир: минута ровного хода — снова просим %ldp",
          (long)_pinnedVideo.height);
}
- (NSString *)xtagsForItag:(NSInteger)itag lastModified:(uint64_t)lastModified {
    for (NSArray *list in [NSArray arrayWithObjects:_allVideo, _allAudio, nil]) {
        for (YTSabrFormat *format in list) {
            if (format.itag == itag && format.lastModified == lastModified) {
                return format.xtags;
            }
        }
    }
    return nil;
}
- (void)noteDeliveredVideoItag:(NSInteger)itag {
    if (itag <= 0) {
        return;
    }
    if (_deliveredItag != 0 && itag != _deliveredItag) {
        _trackChanged = YES;
    }
    _deliveredItag = itag;
    if (_pinnedVideo == nil) {
        for (YTSabrFormat *format in _allVideo) {
            if (format.itag == itag) {
                [self pinVideo:format hard:NO];
                return;
            }
        }
        return;
    }
    if (itag == _pinnedVideo.itag) {
        _pinRefusals = 0;
        return;
    }
    NSLog(@"[YouTube/Подача] Сервер прислал itag %ld вместо закреплённой %ld — "
          @"%@", (long)itag, (long)_pinnedVideo.itag,
          _hardPin ? @"держим свою" : @"принимаем и закрепляем присланную");
    if (_hardPin) {
        _pinRefusals++;
        if (_pinRefusals >= 6 && !_pinRefusalTold && !_liveMode) {
            _pinRefusalTold = YES;
            NSLog(@"[YouTube/Подача] Сервер не даёт выбранную дорожку %ld — "
                  @"переходим на готовые адреса", (long)_pinnedVideo.itag);
            [[NSNotificationCenter defaultCenter]
                postNotificationName:YTSabrPinRefusedNotification object:nil];
        }
        return;
    }
    for (YTSabrFormat *format in _allVideo) {
        if (format.itag == itag) {
            _pinnedVideo = format;
    _toldFormats = NO;
            return;
        }
    }
}
- (BOOL)isVideoItag:(NSInteger)itag {
    for (YTSabrFormat *format in _allVideo) {
        if (format.itag == itag) {
            return YES;
        }
    }
    return NO;
}
#pragma mark Сборка запроса
- (YTProtoWriter *)formatId:(YTSabrFormat *)format {
    YTProtoWriter *writer = [YTProtoWriter writer];
    [writer putVarint:(uint64_t)format.itag field:1];
    if (_liveMode) {
        [writer putVarint:0 field:2];
        [writer putData:[NSData data] field:3];
        return writer;
    }
    [writer putVarint:format.lastModified field:2];
    [writer putString:format.xtags field:3];
    return writer;
}
- (YTProtoWriter *)streamerContext {
    YTProtoWriter *info = [YTProtoWriter writer];
    NSDictionary *who = [YTApi streamClientInfo];
    NSString *make = [who objectForKey:@"make"];
    NSString *model = [who objectForKey:@"model"];
    if ([make length] > 0) {
        [info putString:make field:12];
    }
    if ([model length] > 0) {
        [info putString:model field:13];
    }
    [info putVarint:(uint64_t)[[who objectForKey:@"number"] integerValue] field:16];
    [info putString:[who objectForKey:@"version"] field:17];
    [info putString:[who objectForKey:@"osName"] field:18];
    [info putString:[who objectForKey:@"osVersion"] field:19];
    [info putString:[NSString stringWithFormat:@"%@_%@", [YTApi hl], [YTApi gl]]
              field:1];
    YTProtoWriter *context = [YTProtoWriter writer];
    [context putMessage:info field:1];
    NSData *token = [self decodedToken];
    if (token != nil) {
        [context putData:token field:2];
    }
    if (_playbackCookie != nil) {
        [context putData:_playbackCookie field:3];
    }
    YTProtoWriter *inner = [YTProtoWriter writer];
    [inner putVarint:5 field:1];
    YTProtoWriter *four = [YTProtoWriter writer];
    [four putMessage:inner field:3];
    [context putMessage:four field:4];
    return context;
}
- (NSData *)decodedToken {
    return [YTSabr dataFromBase64Url:_poToken];
}
+ (NSData *)dataFromBase64Url:(NSString *)source {
    if ([source length] == 0) {
        return nil;
    }
    NSMutableString *text = [NSMutableString stringWithString:source];
    [text replaceOccurrencesOfString:@"-" withString:@"+"
                             options:0 range:NSMakeRange(0, [text length])];
    [text replaceOccurrencesOfString:@"_" withString:@"/"
                             options:0 range:NSMakeRange(0, [text length])];
    while ([text length] % 4 != 0) {
        [text appendString:@"="];
    }
    return [[NSData alloc] initWithBase64Encoding:text];
}
- (YTProtoWriter *)clientState:(int64_t)startMs {
    YTProtoWriter *state = [YTProtoWriter writer];
    CGRect bounds = [[UIScreen mainScreen] bounds];
    CGFloat scale = 1.0;
    if ([[UIScreen mainScreen] respondsToSelector:@selector(scale)]) {
        scale = [[UIScreen mainScreen] scale];
    }
    NSInteger side = (NSInteger)(MAX(bounds.size.width, bounds.size.height) * scale);
    NSInteger edge = (NSInteger)(MIN(bounds.size.width, bounds.size.height) * scale);
    NSInteger wanted = _wantedHeight;
    if (wanted > 0) {
        edge = MAX(edge, wanted);
        side = MAX(side, wanted * 16 / 9);
    } else {
        wanted = [self tierForScreen:edge];
    }
    [state putVarint:(uint64_t)MAX((NSInteger)1, side) field:18];
    [state putVarint:(uint64_t)MAX((NSInteger)1, edge) field:19];
    [state putVarint:(uint64_t)wanted field:21];
    int64_t at = MAX((int64_t)0, startMs);
    if (_liveMode && at > 15000) {
        at -= 15000;
    }
    [state putVarint:_askLiveNow ? (uint64_t)YTLiveNow : (uint64_t)at
               field:28];
    if (_liveMode) {
        static NSString *watchedVideo = nil;
        static NSTimeInterval watchedFrom = 0;
        NSString *current = [self videoId];
        if (watchedFrom <= 0 || ![watchedVideo isEqualToString:current]) {
            watchedVideo = [current copy];
            watchedFrom = [NSDate timeIntervalSinceReferenceDate];
        }
        NSTimeInterval watched =
            [NSDate timeIntervalSinceReferenceDate] - watchedFrom;
        _lastWatchedMs = (int64_t)MAX(0.0, watched * 1000.0);
        [state putVarint:(uint64_t)_lastWatchedMs field:29];
        [state putVarint:(uint64_t)MAX(0.0, watched * 1000.0) field:36];
        [state putVarint:(uint64_t)MAX(0.0,
            ([NSDate timeIntervalSinceReferenceDate] - _sessionFrom) * 1000.0)
                  field:13];
        [state putVarint:0 field:14];
        double kbps = [YTPlaybackStats speedKbps];
        if (kbps > 0) {
            [state putVarint:(uint64_t)(kbps * 1000.0) field:23];
        }
        if (wanted > 0) {
            [state putVarint:(uint64_t)wanted field:16];
        }
    }
    [state putVarint:(_liveMode ? 0 : 1) field:34];
    NSInteger ceiling = MAX([YTStreams deviceMaxHeight], _wantedHeight);
    NSInteger frames = [YTStreams prefersThirtyFrames] ? 30 : 60;
    NSInteger longSide = ceiling * 16 / 9;
    double sample = 2684048.0
        / (1280.0 * 720.0 * 30.0)
        * (double)ceiling * (double)longSide * (double)frames;
    YTProtoWriter *videoCap = [YTProtoWriter writer];
    [videoCap putVarint:2 field:1];
    [videoCap putVarint:1 field:2];
    [videoCap putVarint:(uint64_t)(_portraitFrame ? longSide : ceiling) field:3];
    [videoCap putVarint:(uint64_t)(_portraitFrame ? ceiling : longSide) field:4];
    [videoCap putVarint:(uint64_t)frames field:11];
    [videoCap putVarint:(uint64_t)sample field:12];
    [videoCap putVarint:0 field:15];
    NSString *said = [NSString stringWithFormat:@"%ldx%ld%@, %ld кадр/с, поле 12 = %.0f",
                      (long)(_portraitFrame ? ceiling : longSide),
                      (long)(_portraitFrame ? longSide : ceiling),
                      _portraitFrame ? @" (кадр стоячий)" : @"",
                      (long)frames, sample];
    if (![said isEqualToString:_capsSaid]) {
        _capsSaid = [said copy];
        NSLog(@"[YouTube/Подача] Возможности: %@", said);
    }
    YTProtoWriter *audioCap = [YTProtoWriter writer];
    [audioCap putVarint:1 field:1];
    [audioCap putVarint:2 field:2];
    [audioCap putVarint:0 field:6];
    YTProtoWriter *caps = [YTProtoWriter writer];
    [caps putMessage:videoCap field:1];
    [caps putMessage:audioCap field:2];
    [caps putVarint:249 field:4];
    [caps putVarint:350 field:4];
    [caps putVarint:278 field:4];
    [caps putVarint:3 field:5];
    [state putMessage:caps field:38];
    [state putVarint:3 field:40];
    [state putBool:NO field:58];
    CGSize screen = [[UIScreen mainScreen] bounds].size;
    CGFloat panelScale = [[UIScreen mainScreen] scale];
    NSInteger panel = (NSInteger)(MAX(screen.width, screen.height) * panelScale);
    [state putVarint:(uint64_t)MAX(panel, ceiling) field:59];
    if (_liveMode) {
        [state putBool:YES field:71];
    }
    YTProtoWriter *quality = [YTProtoWriter writer];
    [quality putVarint:0 field:1];
    [quality putVarint:(uint64_t)wanted field:2];
    [quality putVarint:0 field:3];
    [quality putVarint:0 field:4];
    [quality putVarint:0 field:5];
    [quality putVarint:0 field:6];
    [state putMessage:quality field:72];
    [state putVarint:2 field:73];
    [state putBool:NO field:76];
    static const uint8_t flags[18] = {
        0x0a,0x04,0x08,0x01,0x10,0x00, 0x0a,0x04,0x08,0x02,0x10,0x00,
        0x0a,0x04,0x08,0x02,0x10,0x01 };
    [state putData:[NSData dataWithBytes:flags length:sizeof(flags)] field:79];
    if (_requestNumber == 0) {
        [state putVarint:1 field:80];
    }
    if (_liveMode) {
        [state putBool:YES field:85];
    }
    return state;
}
- (NSData *)requestBodyFrom:(int64_t)startMs {
    YTProtoWriter *request = [YTProtoWriter writer];
    int64_t playerMs = startMs;
    if (_liveMode) {
        NSArray *runs = [self heldRuns:YES];
        if ([runs count] > 0) {
            int64_t bufStart = [[[runs objectAtIndex:0] objectAtIndex:2] longLongValue];
            int64_t bufEnd = [[[runs lastObject] objectAtIndex:3] longLongValue];
            int64_t limitMs = (int64_t)(_liveSeekSeconds * 1000.0);
            if (limitMs <= 0 && _liveHeadSeconds > 0) {
                limitMs = (int64_t)(_liveHeadSeconds * 1000.0) - 10000;
            }
            if (limitMs > 0) {
                playerMs = limitMs - 30000;
                if (playerMs < bufEnd) {
                    playerMs = bufEnd;
                }
                if (playerMs < bufStart) {
                    playerMs = bufStart;
                }
                if (playerMs > limitMs - 2000) {
                    playerMs = limitMs - 2000;
                }
            } else {
                if (bufEnd > bufStart) {
                    playerMs = bufEnd - 12000;
                    if (playerMs < bufStart) {
                        playerMs = bufStart;
                    }
                }
            }
        }
    }
    [request putMessage:[self clientState:playerMs] field:1];
    [request putData:_config field:5];
    [self putBufferedRange:request format:_gotVideo video:YES];
    [self putBufferedRange:request format:_gotAudio video:NO];
    BOOL tellFormats = !_toldFormats;
    _toldFormats = YES;
    for (YTSabrFormat *format in _allAudio) {
        if (!tellFormats) {
            break;
        }
        [request putMessage:[self formatId:format] field:16];
    }
    for (YTSabrFormat *format in _allVideo) {
        if (!tellFormats) {
            break;
        }
        if (!_liveMode && _pinnedVideo != nil && format.itag != _pinnedVideo.itag) {
            continue;
        }
        [request putMessage:[self formatId:format] field:17];
    }
    [request putMessage:[self streamerContext] field:19];
    if (_ackResumePoint) {
        YTProtoWriter *ack = [YTProtoWriter writer];
        [ack putVarint:7 field:8];
        [request putMessage:ack field:24];
        _ackResumePoint = NO;
    }
    return [request data];
}
- (int64_t)msIn:(NSDictionary *)times sequence:(NSInteger)sequence part:(NSUInteger)part {
    NSArray *pair = [times objectForKey:[NSNumber numberWithInteger:sequence]];
    if ([pair count] <= part) {
        return 0;
    }
    return [[pair objectAtIndex:part] longLongValue];
}
- (NSArray *)heldRuns:(BOOL)isVideo {
    NSDictionary *storage = isVideo ? _videoSegments : _audioSegments;
    NSDictionary *times = isVideo ? _videoTimes : _audioTimes;
    NSArray *keys;
    @synchronized (self) {
        NSMutableSet *all = [NSMutableSet setWithArray:[storage allKeys]];
        [all unionSet:(isVideo ? _claimedVideo : _claimedAudio)];
        keys = [[all allObjects] sortedArrayUsingSelector:@selector(compare:)];
    }
    NSMutableArray *runs = [NSMutableArray array];
    NSInteger first = 0;
    NSInteger last = 0;
    for (NSNumber *key in keys) {
        NSInteger sequence = [key integerValue];
        if (first != 0 && sequence == last + 1) {
            last = sequence;
            continue;
        }
        if (first != 0) {
            [runs addObject:[self runFrom:first to:last times:times]];
        }
        first = sequence;
        last = sequence;
    }
    if (first != 0) {
        [runs addObject:[self runFrom:first to:last times:times]];
    }
    return runs;
}
- (void)noteLiveSeen:(NSInteger)sequence at:(int64_t)startMs {
    if (!_liveMode || _liveSeenSeq > 0 || sequence <= 0) {
        return;
    }
    _liveSeenSeq = sequence;
    _liveSeenMs = startMs;
}
- (NSArray *)runFrom:(NSInteger)first to:(NSInteger)last times:(NSDictionary *)times {
    int64_t head = [self msIn:times sequence:first part:0];
    int64_t tail = [self msIn:times sequence:last part:0];
    int64_t span = [self msIn:times sequence:last part:1];
    return [NSArray arrayWithObjects:
        [NSNumber numberWithInteger:first],
        [NSNumber numberWithInteger:last],
        [NSNumber numberWithLongLong:head],
        [NSNumber numberWithLongLong:tail + span],
        [NSNumber numberWithLongLong:tail],
        nil];
}
- (void)putBufferedRange:(YTProtoWriter *)request
                  format:(YTSabrFormat *)format
                   video:(BOOL)isVideo {
    if (format == nil) {
        return;
    }
    NSArray *runs = [self heldRuns:isVideo];
    if (_liveMode && [runs count] > 0) {
        NSMutableString *said = [NSMutableString string];
        for (NSArray *held in runs) {
            [said appendFormat:@"%@%ld…%ld", [said length] > 0 ? @", " : @"",
                (long)[[held objectAtIndex:0] integerValue],
                (long)[[held objectAtIndex:1] integerValue]];
        }
        if (_liveMode && [self shouldSayRuns]) {
            NSLog(@"[YouTube/Подача] Эфир: заявляем набранное — %@", said);
        }
    }
    for (NSArray *held in runs) {
        [self putOneRange:request format:format held:held];
    }
}
- (BOOL)shouldSayRuns {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - _runsSaidAt < 30.0) {
        return NO;
    }
    _runsSaidAt = now;
    return YES;
}
- (void)putOneRange:(YTProtoWriter *)request
             format:(YTSabrFormat *)format
               held:(NSArray *)held {
    NSInteger first = [[held objectAtIndex:0] integerValue];
    NSInteger last = [[held objectAtIndex:1] integerValue];
    int64_t head = [[held objectAtIndex:2] longLongValue];
    int64_t end = [[held objectAtIndex:3] longLongValue];
    if (last <= 0 || first <= 0) {
        return;
    }
    YTProtoWriter *range = [YTProtoWriter writer];
    [range putMessage:[self formatId:format] field:1];
    [range putVarint:(uint64_t)head field:2];
    [range putVarint:(uint64_t)MAX((int64_t)0, end - head) field:3];
    [range putVarint:(uint64_t)first field:4];
    [range putVarint:(uint64_t)last field:5];
    [request putMessage:range field:3];
}
#pragma mark Разбор ответа
- (int64_t)fragmentDurationMs:(NSData *)body video:(BOOL)isVideo {
    NSData *raw = isVideo ? _videoInit : _audioInit;
    if ([raw length] == 0 || [body length] == 0) {
        return 0;
    }
    YTTrackInit *init = isVideo ? _videoInitParsed : _audioInitParsed;
    NSData *from = isVideo ? _videoInitParsedFrom : _audioInitParsedFrom;
    if (init == nil || from != raw) {
        init = [YTMp4 parseInit:raw];
        if (isVideo) {
            _videoInitParsed = init;
            _videoInitParsedFrom = raw;
        } else {
            _audioInitParsed = init;
            _audioInitParsedFrom = raw;
        }
    }
    if (init == nil || init.timescale == 0) {
        return 0;
    }
    YTFragment *parsed = [YTMp4 parseFragment:body init:init];
    uint64_t ticks = 0;
    for (YTSample *sample in parsed.samples) {
        ticks += sample.duration;
    }
    return (int64_t)(ticks * 1000ULL / init.timescale);
}
- (YTSabrHeader *)parseHeader:(NSData *)body {
    YTSabrHeader *header = [[YTSabrHeader alloc] init];
    NSMutableString *fields = [NSMutableString string];
    NSData *range = nil;
    YTProtoReader *reader = [YTProtoReader readerWithData:body];
    while ([reader next]) {
        NSUInteger number = [reader field];
        switch (number) {
            case 1: header.headerId = (NSUInteger)[reader takeVarint]; break;
            case 3: header.itag = (NSInteger)[reader takeVarint]; break;
            case 4: header.lastModified = [reader takeVarint]; break;
            case 8: header.isInit = ([reader takeVarint] != 0); break;
            case 9: header.sequence = (NSInteger)[reader takeVarint]; break;
            case 11: header.startMs = (int64_t)[reader takeVarint]; break;
            case 12: header.durationMs = (int64_t)[reader takeVarint]; break;
            case 14: header.contentLength = [reader takeVarint]; break;
            case 15: range = [reader takeData]; break;
            default: break;
        }
        uint64_t value = [reader takeVarint];
        NSData *bytes = [reader takeData];
        [fields appendFormat:@"%@%lu=%@", [fields length] > 0 ? @" " : @"",
            (unsigned long)number,
            bytes != nil
                ? [NSString stringWithFormat:@"<%lu>", (unsigned long)[bytes length]]
                : [NSString stringWithFormat:@"%llu", value]];
    }
    if (header.durationMs <= 0 && range != nil) {
        [self applyTimeRange:range to:header];
    }
    if (!header.isInit && header.durationMs <= 0) {
        NSLog(@"[YouTube/Подача] Заголовок без времени (%lu байт): %@",
              (unsigned long)[body length], fields);
    }
    return header;
}
- (void)applyTimeRange:(NSData *)body to:(YTSabrHeader *)header {
    YTProtoReader *reader = [YTProtoReader readerWithData:body];
    int64_t start = 0;
    int64_t length = 0;
    int64_t scale = 0;
    while ([reader next]) {
        switch ([reader field]) {
            case 1: start = (int64_t)[reader takeVarint]; break;
            case 2: length = (int64_t)[reader takeVarint]; break;
            case 3: scale = (int64_t)[reader takeVarint]; break;
            default: break;
        }
    }
    if (scale <= 0) {
        return;
    }
    header.startMs = start * 1000 / scale;
    header.durationMs = length * 1000 / scale;
}
- (void)parseFormatInit:(NSData *)body {
    NSTimeInterval said = [NSDate timeIntervalSinceReferenceDate];
    if (said - _formatInitSaidAt > 60.0) {
        _formatInitSaidAt = said;
        NSLog(@"[YouTube/Подача] Часть №42 (%lu байт): %@",
              (unsigned long)[body length], [self dumpProto:body depth:2]);
    }
    YTProtoReader *reader = [YTProtoReader readerWithData:body];
    NSInteger itag = 0;
    uint64_t lastModified = 0;
    NSInteger count = 0;
    int64_t durationMs = 0;
    while ([reader next]) {
        switch ([reader field]) {
            case 2: {
                YTProtoReader *inner = [YTProtoReader readerWithData:[reader takeData]];
                while ([inner next]) {
                    if ([inner field] == 1) {
                        itag = (NSInteger)[inner takeVarint];
                    } else if ([inner field] == 2) {
                        lastModified = [inner takeVarint];
                    }
                }
                break;
            }
            case 3: durationMs = (int64_t)[reader takeVarint]; break;
            case 4: count = (NSInteger)[reader takeVarint]; break;
            default: break;
        }
    }
    if (_liveMode && lastModified > 0) {
        YTSabrFormat *got = [self isVideoItag:itag] ? _gotVideo : _gotAudio;
        if (got != nil && got.itag == itag && got.lastModified != lastModified) {
            NSLog(@"[YouTube/Подача] Эфир: дорожка %ld сменила версию "
                  @"(%llu → %llu) — перечень набранного начинаем заново",
                  (long)itag, got.lastModified, lastModified);
            YTSabrFormat *fresh = [YTSabrFormat formatWithItag:itag
                                                  lastModified:lastModified];
            fresh.xtags = got.xtags;
            if ([self isVideoItag:itag]) {
                _gotVideo = fresh;
            } else {
                _gotAudio = fresh;
            }
            _liveSeenSeq = 0;
            _liveSeenMs = 0;
        }
    }
    if (![self isVideoItag:itag]) {
        return;
    }
    if (count > 0) {
        _videoSegmentCount = count;
    }
    if (durationMs > 0) {
        _duration = (NSTimeInterval)durationMs / 1000.0;
    }
    _playingItag = itag;
    NSLog(@"[YouTube/Подача] Дорожка %ld: фрагментов %ld, %.0f с",
          (long)itag, (long)count, _duration);
}
- (NSString *)boxesIn:(NSData *)data {
    NSMutableString *names = [NSMutableString string];
    const uint8_t *bytes = (const uint8_t *)[data bytes];
    NSUInteger length = [data length];
    NSUInteger at = 0;
    for (NSUInteger n = 0; n < 3 && at + 8 <= length; n++) {
        uint64_t size = ((uint64_t)bytes[at] << 24) | ((uint64_t)bytes[at + 1] << 16) |
                        ((uint64_t)bytes[at + 2] << 8) | (uint64_t)bytes[at + 3];
        [names appendFormat:@"%@%c%c%c%c(%llu)", n > 0 ? @" " : @"",
            bytes[at + 4], bytes[at + 5], bytes[at + 6], bytes[at + 7], size];
        if (size < 8) {
            break;
        }
        at += (NSUInteger)size;
    }
    return names;
}
- (BOOL)fragmentIsWhole:(NSData *)body expected:(uint64_t)expected {
    const uint8_t *bytes = (const uint8_t *)[body bytes];
    NSUInteger length = [body length];
    BOOL webm = (length >= 4 && bytes[0] == 0x1A && bytes[1] == 0x45 &&
                 bytes[2] == 0xDF && bytes[3] == 0xA3);
    if (webm) {
        return expected == 0 || (uint64_t)length == expected;
    }
    {
        NSUInteger at = 0;
        BOOL broken = NO;
        while (at < length) {
            if (at + 8 > length) {
                broken = YES;
                break;
            }
            uint64_t size = ((uint64_t)bytes[at] << 24) | ((uint64_t)bytes[at + 1] << 16) |
                            ((uint64_t)bytes[at + 2] << 8) | (uint64_t)bytes[at + 3];
            for (NSUInteger i = 4; i < 8; i++) {
                if (bytes[at + i] < 0x20 || bytes[at + i] > 0x7E) {
                    broken = YES;
                }
            }
            if (broken) {
                break;
            }
            if (size == 1) {
                if (at + 16 > length) {
                    broken = YES;
                    break;
                }
                size = 0;
                for (NSUInteger i = 8; i < 16; i++) {
                    size = (size << 8) | bytes[at + i];
                }
            } else if (size == 0) {
                size = length - at;
            }
            if (size < 8 || (uint64_t)at + size > (uint64_t)length) {
                broken = YES;
                break;
            }
            at += (NSUInteger)size;
        }
        if (!broken) {
            return YES;
        }
    }
    return expected > 0 && (uint64_t)length == expected;
}
- (NSString *)nameOfPart:(NSUInteger)type {
    switch (type) {
        case YTUmpMediaHeader:          return @"заголовок";
        case YTUmpMedia:                return @"кусок";
        case YTUmpMediaEnd:             return @"конец";
        case YTUmpNextRequestPolicy:    return @"правила";
        case YTUmpFormatInitialization: return @"сведения";
        case YTUmpLiveHead:             return @"эфир";
        case YTUmpRedirect:             return @"переезд";
        case YTUmpError:                return @"отказ";
        case YTUmpProtectionStatus:     return @"подлинность";
        case YTUmpReload:               return @"перезапрос";
        case YTUmpStartPolicy:          return @"начало";
        case YTUmpRequestId:            return @"метка";
        case YTUmpCancelPolicy:         return @"отмена";
        default:                        return nil;
    }
}
- (void)handlePart:(YTUmpPart *)part {
    NSString *name = [self nameOfPart:part.type];
    [_seen appendFormat:@"%@%@:%lu",
        [_seen length] > 0 ? @" " : @"",
        name ?: [NSString stringWithFormat:@"#%lu", (unsigned long)part.type],
        (unsigned long)part.size];
    switch (part.type) {
        case YTUmpMediaHeader: {
            YTSabrHeader *header = [self parseHeader:part.body];
            NSNumber *key = [NSNumber numberWithUnsignedInteger:header.headerId];
            [_openHeaders setObject:header forKey:key];
            [_openBodies setObject:[NSMutableData data] forKey:key];
            break;
        }
        case YTUmpMedia: {
            if ([part.body length] < 1) {
                break;
            }
            uint8_t headerId = ((const uint8_t *)[part.body bytes])[0];
            NSMutableData *body = [_openBodies objectForKey:
                [NSNumber numberWithUnsignedInteger:headerId]];
            [body appendBytes:(const uint8_t *)[part.body bytes] + 1
                       length:[part.body length] - 1];
            break;
        }
        case YTUmpMediaEnd: {
            if ([part.body length] < 1) {
                break;
            }
            NSNumber *key = [NSNumber numberWithUnsignedInteger:
                ((const uint8_t *)[part.body bytes])[0]];
            YTSabrHeader *header = [_openHeaders objectForKey:key];
            NSData *body = (part.media != nil) ? part.media : [_openBodies objectForKey:key];
            [_openHeaders removeObjectForKey:key];
            [_openBodies removeObjectForKey:key];
            if (header == nil || [body length] == 0) {
                if (header != nil && !header.isInit) {
                    NSLog(@"[YouTube/Подача] Фрагмент №%ld (itag %ld) не собрался — "
                          @"выброшен, сервер пришлёт его снова",
                          (long)header.sequence, (long)header.itag);
                }
                break;
            }
            BOOL isVideo = [self isVideoItag:header.itag];
            if (![self fragmentIsWhole:body expected:header.contentLength]) {
                NSLog(@"[YouTube/Подача] Фрагмент %@ №%ld пришёл неполным: "
                      @"%lu из %llu байт, боксы: %@ — выброшен, сервер пришлёт снова",
                      isVideo ? @"видео" : @"звука", (long)header.sequence,
                      (unsigned long)[body length], header.contentLength,
                      [self boxesIn:body]);
                break;
            }
            if (!header.isInit && [body length] > 8) {
                const uint8_t *bytes = [body bytes];
                if (memcmp(bytes + 4, "moof", 4) != 0) {
                    NSUInteger at = 0;
                    NSUInteger media = NSNotFound;
                    while (at + 8 <= [body length]) {
                        uint32_t size = ((uint32_t)bytes[at] << 24)
                                      | ((uint32_t)bytes[at + 1] << 16)
                                      | ((uint32_t)bytes[at + 2] << 8)
                                      | (uint32_t)bytes[at + 3];
                        if (memcmp(bytes + at + 4, "moof", 4) == 0) {
                            media = at;
                            break;
                        }
                        if (size < 8 || at + size > [body length]) {
                            break;
                        }
                        at += size;
                    }
                    if (media != NSNotFound && media > 0) {
                        NSData *head = [body subdataWithRange:NSMakeRange(0, media)];
                        if (isVideo && _videoInit == nil) {
                            _videoInit = head;
                            _videoInitItag = header.itag;
                            [self keepVideoInit:head itag:header.itag];
                            [self noteDeliveredVideoItag:header.itag];
                            NSLog(@"[YouTube/Подача] Эфир: заголовок дорожки %ld "
                                  @"взят из куска (%lu б)",
                                  (long)header.itag, (unsigned long)media);
                        } else if (isVideo && header.itag > 0 &&
                                   [self videoInitForItag:header.itag] == nil) {
                            [self keepVideoInit:head itag:header.itag];
                            _videoInit = head;
                            _videoInitItag = header.itag;
                            NSLog(@"[YouTube/Подача] Эфир: заголовок дорожки %ld "
                                  @"взят из её куска (%lu б)",
                                  (long)header.itag, (unsigned long)media);
                        } else if (!isVideo && _audioInit == nil) {
                            _audioInit = head;
                            _audioInitItag = header.itag;
                            NSLog(@"[YouTube/Подача] Эфир: заголовок звука %ld "
                                  @"взят из куска (%lu б)",
                                  (long)header.itag, (unsigned long)media);
                        }
                        body = [body subdataWithRange:
                            NSMakeRange(media, [body length] - media)];
                    }
                }
            }
            if (_liveMode && _liveStartSeconds <= 0 && isVideo && header.startMs > 0) {
                _liveStartSeconds = header.startMs / 1000.0;
                NSLog(@"[YouTube/Подача] Эфир: живой край на %lld с",
                      header.startMs / 1000);
            }
            if (header.isInit) {
                if (isVideo) {
                    _videoInit = body;
                    _videoInitItag = header.itag;
                    [self keepVideoInit:body itag:header.itag];
                    [self noteDeliveredVideoItag:header.itag];
                } else {
                    _audioInit = body;
                    _audioInitItag = header.itag;
                }
                break;
            }
            BOOL repeat = ([(isVideo ? _videoSegments : _audioSegments)
                objectForKey:[NSNumber numberWithInteger:header.sequence]] != nil);
            @synchronized (self) {
                [(isVideo ? _videoSegments : _audioSegments)
                    setObject:body
                       forKey:[NSNumber numberWithInteger:header.sequence]];
                if (isVideo && header.itag > 0) {
                    if (_videoItags == nil) {
                        _videoItags = [[NSMutableDictionary alloc] init];
                    }
                    [_videoItags setObject:[NSNumber numberWithInteger:header.itag]
                                    forKey:[NSNumber numberWithInteger:header.sequence]];
                }
            }
            [self capStorage:(isVideo ? _videoSegments : _audioSegments)
                        keep:(YTTightMemory() ? (isVideo ? 10 : 8)
                                              : (isVideo ? 24 : 16))];
            if (isVideo) {
                [self noteDeliveredVideoItag:header.itag];
            }
            NSMutableDictionary *times = (isVideo ? _videoTimes : _audioTimes);
            int64_t span = header.durationMs;
            if (_liveMode && span <= 0) {
                span = [self fragmentDurationMs:body video:isVideo];
            }
            if (_liveMode && span <= 0) {
                NSNumber *before = [NSNumber numberWithInteger:header.sequence - 1];
                NSArray *pair = [times objectForKey:before];
                if ([pair count] == 2) {
                    int64_t start = [[pair objectAtIndex:0] longLongValue];
                    int64_t gap = header.startMs - start;
                    int64_t cap = MAX((int64_t)15000, [self typicalSpanMs:isVideo] * 5 / 2);
                    if (gap >= 100 && gap <= cap) {
                        span = gap;
                        [times setObject:[NSArray arrayWithObjects:
                                             [NSNumber numberWithLongLong:start],
                                             [NSNumber numberWithLongLong:gap],
                                             nil]
                                  forKey:before];
                    }
                }
            }
            [times setObject:[NSArray arrayWithObjects:
                              [NSNumber numberWithLongLong:header.startMs],
                              [NSNumber numberWithLongLong:span],
                              nil]
                   forKey:[NSNumber numberWithInteger:header.sequence]];
            YTSabrFormat *got = [YTSabrFormat formatWithItag:header.itag
                                                lastModified:header.lastModified];
            got.xtags = [self xtagsForItag:header.itag lastModified:header.lastModified];
            if (isVideo) {
                _gotVideo = got;
                _lastVideoSeq = MAX(_lastVideoSeq, header.sequence);
                _videoFilledMs = MAX(_videoFilledMs, header.startMs + header.durationMs);
                if (_firstVideoSeq == 0 || header.sequence < _firstVideoSeq) {
                    _firstVideoSeq = header.sequence;
                }
                [self noteLiveSeen:header.sequence at:header.startMs];
            } else {
                _gotAudio = got;
                _lastAudioSeq = MAX(_lastAudioSeq, header.sequence);
                _audioFilledMs = MAX(_audioFilledMs, header.startMs + header.durationMs);
                if (_firstAudioSeq == 0 || header.sequence < _firstAudioSeq) {
                    _firstAudioSeq = header.sequence;
                }
            }
            _received++;
            _lastMediaAt = [NSDate timeIntervalSinceReferenceDate];
            if (!repeat) {
                _delivered++;
                _liveResumeAt = 0;
                _liveRefusedSince = 0;
                _lastDeliveryAt = [NSDate timeIntervalSinceReferenceDate];
                [self restorePreferredRung];
            }
            NSLog(@"[YouTube/Подача] Фрагмент %@ №%ld: %lu КБ (itag %ld), "
                  @"%.2f + %.2f с, боксы: %@%@",
                  isVideo ? @"видео" : @"звука", (long)header.sequence,
                  (unsigned long)([body length] / 1024), (long)header.itag,
                  header.startMs / 1000.0, header.durationMs / 1000.0,
                  [self boxesIn:body], repeat ? @" (повтор)" : @"");
            break;
        }
        case YTUmpLiveHead: {
            NSTimeInterval said = [NSDate timeIntervalSinceReferenceDate];
            if (said - _liveHeadSaidAt > 60.0) {
                _liveHeadSaidAt = said;
                NSLog(@"[YouTube/Подача] Часть №31 (%lu байт): %@",
                      (unsigned long)[part.body length],
                      [self dumpProto:part.body depth:1]);
            }
            YTProtoReader *reader = [YTProtoReader readerWithData:part.body];
            int64_t headSeq = 0;
            int64_t headMs = 0;
            int64_t time = 0;
            int64_t scale = 0;
            int64_t seekMs = 0;
            int64_t seekScale = 0;
            while ([reader next]) {
                switch ([reader field]) {
                    case 3: headSeq = (int64_t)[reader takeVarint]; break;
                    case 4: headMs = (int64_t)[reader takeVarint]; break;
                    case 12: time = (int64_t)[reader takeVarint]; break;
                    case 13: scale = (int64_t)[reader takeVarint]; break;
                    case 14: seekMs = (int64_t)[reader takeVarint]; break;
                    case 15: seekScale = (int64_t)[reader takeVarint]; break;
                }
            }
            if (seekMs > 0 && seekScale > 0) {
                _liveSeekSeconds = (NSTimeInterval)seekMs / (NSTimeInterval)seekScale;
                _liveSeekSeenAt = [NSDate timeIntervalSinceReferenceDate];
            }
            if (headSeq > 0) {
                _liveHeadSequence = headSeq;
            }
            if (headMs > 0) {
                time = headMs;
                scale = 1000;
                [YTSabr rememberLiveHead:headMs / 1000.0 forVideo:[self videoId]];
            }
            if (time > 0 && scale > 0) {
                NSTimeInterval fresh = (NSTimeInterval)time / (NSTimeInterval)scale;
                if (_liveHeadSeconds <= 0) {
                    NSLog(@"[YouTube/Подача] Эфир: край на %.0f с", fresh);
                }
                _liveHeadSeconds = fresh;
            }
            break;
        }
        case YTUmpFormatInitialization:
            [self parseFormatInit:part.body];
            break;
        case YTUmpNextRequestPolicy: {
            YTProtoReader *reader = [YTProtoReader readerWithData:part.body];
            NSTimeInterval policyNow = [NSDate timeIntervalSinceReferenceDate];
            if (_liveMode && policyNow - _policySaidAt > 60.0) {
                _policySaidAt = policyNow;
                NSLog(@"[YouTube/Подача] Правила (%lu байт): %@",
                      (unsigned long)[part.body length],
                      [self dumpProto:part.body depth:1]);
            }
            while ([reader next]) {
                if ([reader field] == 7) {
                    _playbackCookie = [reader takeData];
                } else if ([reader field] == 4) {
                    _backoffMs = (int64_t)[reader takeVarint];
                }
            }
            break;
        }
        case YTUmpRedirect: {
            YTProtoReader *reader = [YTProtoReader readerWithData:part.body];
            while ([reader next]) {
                if ([reader field] == 1) {
                    NSString *moved = [reader takeString];
                    if ([moved length] > 0) {
                        _url = [moved copy];
                        _redirected = YES;
                        _toldFormats = NO;
                        NSLog(@"[YouTube/Подача] Переезд на другой узел");
                    }
                }
            }
            break;
        }
        case YTUmpProtectionStatus: {
            YTProtoReader *reader = [YTProtoReader readerWithData:part.body];
            while ([reader next]) {
                if ([reader field] == 1) {
                    uint64_t status = [reader takeVarint];
                    if (status != 1) {
                        NSLog(@"[YouTube/Подача] Требуется подтверждение "
                              @"подлинности (состояние %llu)", status);
                    }
                }
            }
            break;
        }
        case YTUmpReload: {
            YTProtoReader *outer = [YTProtoReader readerWithData:part.body];
            while ([outer next]) {
                if ([outer field] != 1) {
                    continue;
                }
                YTProtoReader *inner = [YTProtoReader readerWithData:[outer takeData]];
                while ([inner next]) {
                    if ([inner field] == 1) {
                        _reloadToken = [[inner takeString] copy];
                    }
                }
            }
            NSLog(@"[YouTube/Подача] Сервер просит обновить ответ /player "
                  @"(токен %@)", [_reloadToken length] > 0
                      ? [NSString stringWithFormat:@"%lu знаков",
                            (unsigned long)[_reloadToken length]]
                      : @"не найден");
            _needsReload = YES;
            break;
        }
        case YTUmpError: {
            NSString *reason = nil;
            YTProtoReader *reader = [YTProtoReader readerWithData:part.body];
            while ([reader next]) {
                if ([reader field] == 1) {
                    reason = [reader takeString];
                }
            }
            NSLog(@"[YouTube/Подача] Отказ: %@", reason ?: @"без объяснения");
            if ([reason rangeOfString:@"no_video_selected"].location != NSNotFound) {
                _refusedNoVideo = YES;
            }
            break;
        }
        case YTUmpResumePoint: {
            _ackResumePoint = YES;
            NSTimeInterval saidResume = [NSDate timeIntervalSinceReferenceDate];
            if (saidResume - _liveResumeDumpAt > 60.0) {
                _liveResumeDumpAt = saidResume;
                NSLog(@"[YouTube/Подача] Часть №69 (%lu байт): %@",
                      (unsigned long)[part.body length],
                      [self dumpProto:part.body depth:2]);
            }
            if (_liveRefusedSince <= 0) {
                _liveRefusedSince = [NSDate timeIntervalSinceReferenceDate];
            }
            int64_t resumeSeq = 0;
            YTProtoReader *outer = [YTProtoReader readerWithData:part.body];
            while ([outer next]) {
                if ([outer field] != 1) {
                    continue;
                }
                YTProtoReader *mid = [YTProtoReader readerWithData:[outer takeData]];
                while ([mid next]) {
                    if ([mid field] != 1) {
                        continue;
                    }
                    YTProtoReader *inner = [YTProtoReader readerWithData:[mid takeData]];
                    while ([inner next]) {
                        if ([inner field] == 9) {
                            resumeSeq = (int64_t)[inner takeVarint];
                        }
                    }
                }
            }
            if (resumeSeq > 0 && _liveHeadSequence > 0 && _liveHeadSeconds > 0) {
                int64_t behind = _liveHeadSequence - resumeSeq;
                if (behind > 0) {
                    NSTimeInterval span = [self typicalSpanMs:YES] / 1000.0;
                    if (span <= 0) {
                        span = 5.0;
                    }
                    NSTimeInterval at = _liveHeadSeconds - (NSTimeInterval)behind * span;
                    if (at > 0 && (_liveResumeAt <= 0 || ABS(at - _liveResumeAt) > 1.0)) {
                        _liveResumeAt = at;
                        _liveResumeSaidAt = [NSDate timeIntervalSinceReferenceDate];
                        NSLog(@"[YouTube/Подача] Эфир: сервер просит продолжить "
                              @"с куска №%lld — это %.0f с, на %.0f с позади края",
                              resumeSeq, at, _liveHeadSeconds - at);
                    }
                }
            }
            break;
        }
        default: {
            NSNumber *key = [NSNumber numberWithUnsignedInteger:part.type];
            if (_unknownSeen == nil) {
                _unknownSeen = [NSMutableDictionary dictionary];
            }
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            NSNumber *last = [_unknownSeen objectForKey:key];
            if (last == nil || now - [last doubleValue] > 60.0) {
                [_unknownSeen setObject:[NSNumber numberWithDouble:now]
                                 forKey:key];
                NSLog(@"[YouTube/Подача] Часть №%lu (%lu байт): %@",
                      (unsigned long)part.type,
                      (unsigned long)[part.body length],
                      [self dumpProto:part.body depth:2]);
            }
            break;
        }
    }
}
- (NSString *)dumpProto:(NSData *)body depth:(NSInteger)depth {
    NSMutableString *out = [NSMutableString string];
    YTProtoReader *reader = [YTProtoReader readerWithData:body];
    while ([reader next]) {
        NSUInteger number = [reader field];
        uint64_t value = [reader takeVarint];
        NSData *bytes = [reader takeData];
        [out appendFormat:@"%@%lu=", [out length] > 0 ? @" " : @"",
            (unsigned long)number];
        if (bytes == nil) {
            [out appendFormat:@"%llu", value];
            continue;
        }
        NSString *text = [[NSString alloc] initWithData:bytes
                                               encoding:NSUTF8StringEncoding];
        BOOL printable = [text length] > 0;
        for (NSUInteger i = 0; printable && i < [text length]; i++) {
            unichar one = [text characterAtIndex:i];
            printable = (one >= 32 && one < 127);
        }
        if (printable) {
            [out appendFormat:@"\"%@\"", text];
        } else if (depth > 0 && [bytes length] > 0) {
            [out appendFormat:@"{%@}", [self dumpProto:bytes depth:depth - 1]];
        } else {
            const uint8_t *raw = [bytes bytes];
            NSMutableString *hex = [NSMutableString string];
            for (NSUInteger i = 0; i < MIN((NSUInteger)12, [bytes length]); i++) {
                [hex appendFormat:@"%02x", raw[i]];
            }
            [out appendFormat:@"<%lu:%@>", (unsigned long)[bytes length], hex];
        }
    }
    return out;
}
#pragma mark Запрос
static NSMutableDictionary *YTLiveHeads = nil;
+ (void)rememberLiveHead:(NSTimeInterval)seconds forVideo:(NSString *)videoId {
    if ([videoId length] == 0 || seconds <= 0) {
        return;
    }
    @synchronized ([YTSabr class]) {
        if (YTLiveHeads == nil) {
            YTLiveHeads = [NSMutableDictionary dictionary];
        }
        [YTLiveHeads setObject:[NSArray arrayWithObjects:
                                   [NSNumber numberWithDouble:seconds],
                                   [NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]],
                                   nil]
                        forKey:videoId];
    }
}
+ (NSTimeInterval)rememberedLiveHeadForVideo:(NSString *)videoId {
    if ([videoId length] == 0) {
        return 0;
    }
    @synchronized ([YTSabr class]) {
        NSArray *pair = [YTLiveHeads objectForKey:videoId];
        if ([pair count] != 2) {
            return 0;
        }
        NSTimeInterval head = [[pair objectAtIndex:0] doubleValue];
        NSTimeInterval at = [[pair objectAtIndex:1] doubleValue];
        NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - at;
        if (age < 0 || age > 600) {
            return 0;
        }
        return head + age;
    }
}
- (BOOL)requestVideo:(YTSabrFormat *)video
               audio:(YTSabrFormat *)audio
              fromMs:(int64_t)startMs {
    if (_liveMode && startMs == 0 && _liveStartHint > 0) {
        startMs = (int64_t)(_liveStartHint * 1000.0);
        NSLog(@"[YouTube/Подача] Эфир: продолжаем с %.0f с — там стоит показ",
              _liveStartHint);
    }
    if (_liveMode && startMs == 0) {
        NSTimeInterval known = [YTSabr rememberedLiveHeadForVideo:[self videoId]];
        if (known > 0) {
            startMs = (int64_t)(MAX(0.0, known - (NSTimeInterval)YTLiveCushion) * 1000.0);
            NSLog(@"[YouTube/Подача] Эфир: край помним с прошлой сессии — "
                  @"просим сразу с %.0f с", startMs / 1000.0);
        }
    }
    if (_liveMode && startMs == 0) {
        _askLiveNow = YES;
        NSLog(@"[YouTube/Подача] Эфир: края не знаем — просим играющее сейчас");
    }
    for (NSInteger attempt = 0; attempt < 3; attempt++) {
        _redirected = NO;
        BOOL sent = [self sendVideo:video audio:audio fromMs:startMs];
        _askLiveNow = NO;
        if (sent) {
            return [self stepToLiveEdge:video audio:audio];
        }
        if (!_redirected) {
            if (_refusedNoVideo && _hardPin && !_softenedPin && _pinnedVideo != nil) {
                NSLog(@"[YouTube/Подача] Закреплённую %ld сервер не принял — "
                      @"предлагаем весь перечень",
                      (long)_pinnedVideo.itag);
                _softenedPin = YES;
                _hardPin = NO;
                _refusedNoVideo = NO;
                _toldFormats = NO;
                continue;
            }
            if (_liveMode && _liveHeadSeconds > 0 && startMs == 0) {
                return [self stepToLiveEdge:video audio:audio];
            }
            return NO;
        }
    }
    NSLog(@"[YouTube/Подача] Слишком много переездов");
    return NO;
}
- (BOOL)restartSession {
    if (!_liveMode) {
        return NO;
    }
    NSTimeInterval tail = [self liveNextTime];
    NSTimeInterval target = tail;
    NSTimeInterval limit = _liveSeekSeconds > 0
        ? _liveSeekSeconds : (_liveHeadSeconds - 10.0);
    if (limit > 0 && (tail <= 0 || limit - tail > 20.0)) {
        target = limit;
    }
    if (target <= 0 && _liveHeadSeconds > 0) {
        target = MAX(0.0, _liveHeadSeconds - (NSTimeInterval)YTLiveCushion);
    }
    if (target <= 0) {
        return NO;
    }
    NSLog(@"[YouTube/Подача] Эфир: сессия застряла на %.0f с (край %.0f с) — "
          @"заводим подачу заново с %.0f с", tail, _liveHeadSeconds, target);
    _playbackCookie = nil;
    _requestNumber = 0;
    _failures = 0;
    _toldFormats = NO;
    [self resetCounters:(int64_t)(target * 1000.0)];
    return [self sendVideo:_video audio:_audio fromMs:(int64_t)(target * 1000.0)];
}
- (BOOL)stepToLiveEdge:(YTSabrFormat *)video audio:(YTSabrFormat *)audio {
    if (!_liveMode || _liveHeadSeconds <= 0) {
        return [_videoSegments count] > 0 || _videoInit != nil;
    }
    BOOL empty = ([_videoSegments count] == 0);
    NSTimeInterval behind = _liveHeadSeconds - _liveStartSeconds;
    if (!empty && (_liveStartSeconds <= 0
                   || behind < (NSTimeInterval)YTLiveCushion + 60.0)) {
        return YES;
    }
    if (empty) {
        NSLog(@"[YouTube/Подача] Эфир: первый ответ пуст — просим у края");
    } else {
        NSLog(@"[YouTube/Подача] Эфир: первый кусок на %.0f с позади края — "
              @"переходим к краю", behind);
    }
    NSTimeInterval targets[3] = {
        MAX(0.0, _liveHeadSeconds - (NSTimeInterval)YTLiveCushion),
        MAX(0.0, _liveHeadSeconds - 30.0),
        _liveHeadSeconds
    };
    for (NSInteger attempt = 0; attempt < 3; attempt++) {
        NSTimeInterval target = targets[attempt];
        [_videoSegments removeAllObjects];
        [_audioSegments removeAllObjects];
        [_videoTimes removeAllObjects];
        [_audioTimes removeAllObjects];
        _playbackCookie = nil;
        _requestNumber = 0;
        _failures = 0;
        _toldFormats = NO;
        [self resetCounters:(int64_t)(target * 1000.0)];
        _liveStartSeconds = 0;
        if ([self sendVideo:video audio:audio fromMs:(int64_t)(target * 1000.0)]
            && [_videoSegments count] > 0) {
            return YES;
        }
        targets[1] = _liveHeadSeconds;
    }
    return [_videoSegments count] > 0 || _videoInit != nil;
}
- (BOOL)sendVideo:(YTSabrFormat *)video
            audio:(YTSabrFormat *)audio
           fromMs:(int64_t)startMs {
    NSMutableURLRequest *request = [self prepareVideo:video audio:audio fromMs:startMs];
    if (request == nil) {
        return NO;
    }
    return [self absorb:[self perform:request]];
}
- (NSMutableURLRequest *)prepareRequestFrom:(NSTimeInterval)playerTime {
    return [self prepareVideo:_video audio:_audio fromMs:(int64_t)(playerTime * 1000.0)];
}
- (NSMutableURLRequest *)prepareVideo:(YTSabrFormat *)video
                                audio:(YTSabrFormat *)audio
                               fromMs:(int64_t)startMs {
    _video = video;
    _audio = audio;
    int64_t ahead = _liveMode ? 15000 : 2000;
    if (!_prefilling && _liveMode && _videoFilledMs > 0
        && startMs < _videoFilledMs - (int64_t)(YTLiveCushion + 30) * 1000) {
        NSLog(@"[YouTube/Подача] Эфир: просьба с %.0f с слишком далеко позади — "
              @"берём %.0f с", startMs / 1000.0, (_videoFilledMs - 40000) / 1000.0);
        startMs = _videoFilledMs - 40000;
    }
    if (!_prefilling && _liveMode && _rangeStartMs > 0 && startMs + 2000 < _rangeStartMs) {
        startMs = MAX(_videoFilledMs, _rangeStartMs);
    }
    if (startMs + 2000 < _rangeStartMs || startMs > _videoFilledMs + ahead) {
        if (!_liveMode) {
            [_videoSegments removeAllObjects];
            [_audioSegments removeAllObjects];
            [_videoTimes removeAllObjects];
            [_audioTimes removeAllObjects];
        }
        [self resetCounters:startMs];
        NSLog(@"[YouTube/Подача] Прыжок на %.0f с — %@",
              startMs / 1000.0,
              _liveMode ? @"набранное остаётся" : @"набранное сброшено");
    }
    if (!_fixed) {
        _url = [[[YTNSig shared] fixUrl:_url] copy];
        _fixed = YES;
    }
    NSString *address = [NSString stringWithFormat:@"%@&alr=yes&cpn=%@&cver=%@&rn=%ld",
        _url,
        [YTApi playbackNonceForVideo:_videoId],
        [YTApi clientVersion:@"TVHTML5"],
        (long)_requestNumber];
    _requestNumber++;
    NSMutableURLRequest *request =
        YTRequest(address, NSURLRequestReloadIgnoringLocalCacheData, 30.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPMethod:@"POST"];
    [request setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    [request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    [request setValue:[YTApi mediaUserAgent] forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    [request setValue:@"https://www.youtube.com/" forHTTPHeaderField:@"Referer"];
    [request setValue:@"stable" forHTTPHeaderField:@"X-Browser-Channel"];
    [request setValue:@"2026" forHTTPHeaderField:@"X-Browser-Year"];
    [request setValue:@"Copyright 2026 Google LLC. All Rights Reserved."
   forHTTPHeaderField:@"X-Browser-Copyright"];
    [request setHTTPShouldHandleCookies:NO];
    NSData *body = [self requestBodyFrom:startMs];
    [request setHTTPBody:body];
    static BOOL replaySaid = NO;
    if (_liveMode && !replaySaid) {
        replaySaid = YES;
        NSLog(@"[YouTube/Повтор] Ролик %@, адрес подачи: %@",
              [self videoId], address);
        NSLog(@"[YouTube/Повтор] Тело запроса (%lu байт, base64): %@",
              (unsigned long)[body length],
              [self base64Of:body]);
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (_liveMode && now - _requestSaidAt > 60.0) {
        _requestSaidAt = now;
        NSLog(@"[YouTube/Подача] Запрос (%lu байт): %@",
              (unsigned long)[body length], [self dumpProto:body depth:2]);
    }
    if (_liveMode) {
        NSMutableString *held = [NSMutableString string];
        for (NSArray *run in [self heldRuns:YES]) {
            [held appendFormat:@"%@%ld…%ld", [held length] ? @"," : @"",
                (long)[[run objectAtIndex:0] integerValue],
                (long)[[run objectAtIndex:1] integerValue]];
        }
        NSLog(@"[YouTube/Такт] rn=%ld 28=%lld 29=%lld печенье=%@ видео=%@ голова=%.0f",
              (long)_requestNumber - 1,
              (long long)(_askLiveNow ? YTLiveNow : MAX((int64_t)0, startMs)),
              (long long)_lastWatchedMs,
              _playbackCookie != nil ? @"да" : @"нет",
              [held length] ? held : @"—",
              _liveHeadSeconds);
    }
    return request;
}
static const NSUInteger YTSabrWarmBytes = 64 * 1024;
static const NSUInteger YTSabrMeasureBytes = 128 * 1024;
- (YTHttpResponse *)perform:(NSMutableURLRequest *)request {
    NSTimeInterval startedAt = [NSDate timeIntervalSinceReferenceDate];
    NSMutableData *body = [NSMutableData data];
    YTUmpCollector *collector = [[YTUmpCollector alloc] init];
    __block BOOL parsing = NO;
    __block unsigned long long received = 0;
    __block NSTimeInterval warmAt = 0;
    __block unsigned long long warmBytes = 0;
    NSTimeInterval idle = _liveMode ? 20.0 : 12.0;
    YTHttpResponse *response = [YTHttp stream:request
                                    idleLimit:idle
                                    onHeaders:^(YTHttpResponse *head) {
        [body setLength:0];
        [collector reset];
        parsing = [head isSuccessful];
        received = 0;
        warmAt = 0;
        warmBytes = 0;
        self->_lastByteSecond = (int32_t)[NSDate timeIntervalSinceReferenceDate];
    }
                                      onChunk:^BOOL(NSData *chunk) {
        received += [chunk length];
        if (parsing) {
            [collector feed:chunk];
        } else {
            [body appendData:chunk];
        }
        self->_lastByteSecond = (int32_t)[NSDate timeIntervalSinceReferenceDate];
        if (warmAt == 0 && received >= YTSabrWarmBytes) {
            warmAt = [NSDate timeIntervalSinceReferenceDate];
            warmBytes = received;
        }
        return YES;
    }];
    response.body = body;
    response.streamed = parsing ? collector : nil;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    unsigned long long measured = received;
    NSTimeInterval from = (response.headersAt > startedAt && response.headersAt < now)
        ? response.headersAt : startedAt;
    if (warmAt > 0 && received >= warmBytes + YTSabrMeasureBytes) {
        measured = received - warmBytes;
        from = warmAt;
    }
    [YTPlaybackStats noteTransfer:(NSUInteger)measured
                          elapsed:now - from
                            paced:_liveMode];
    return response;
}
- (void)noteFailure:(YTHttpResponse *)response {
    _failures++;
    NSLog(@"[YouTube/Подача] Запрос %ld не удался: код %ld, отказ подряд %ld",
          (long)_requestNumber - 1, (long)response.statusCode, (long)_failures);
    if (_failures >= 2 && !_needsReload) {
        _needsReload = YES;
        _reloadToken = nil;
        NSLog(@"[YouTube/Подача] Подача мертва — просим свежий ответ /player");
    }
}
- (BOOL)absorb:(YTHttpResponse *)response {
    YTUmpCollector *collector = [response.streamed isKindOfClass:[YTUmpCollector class]]
        ? (YTUmpCollector *)response.streamed : nil;
    unsigned long long size = (collector != nil) ? [collector bytes] : [response.body length];
    BOOL cut = (response.error != nil && collector != nil && size > 0);
    if (!cut && (![response isSuccessful] || size == 0)) {
        [self noteFailure:response];
        return NO;
    }
    NSUInteger deliveredBefore = _delivered;
    NSUInteger tail = 0;
    if (collector != nil) {
        NSArray *parts = [collector finish];
        tail = [collector tail];
        for (YTUmpPart *part in parts) {
            @autoreleasepool {
                [self handlePart:part];
            }
        }
    } else {
        [YTUmp read:response.body remainder:&tail handler:^(YTUmpPart *part) {
            [self handlePart:part];
        }];
    }
    NSLog(@"[YouTube/Подача] Части ответа: %@",
          [_seen length] > 0 ? _seen : @"пусто");
    [_seen setString:@""];
    NSLog(@"[YouTube/Подача] Ответ %lu КБ: видео %lu фрагментов, звук %lu, "
          @"заголовки %@/%@%@%@",
          (unsigned long)(size / 1024),
          (unsigned long)[_videoSegments count],
          (unsigned long)[_audioSegments count],
          _videoInit != nil ? @"есть" : @"нет",
          _audioInit != nil ? @"есть" : @"нет",
          tail > 0 ? @", хвост не разобран" : @"",
          cut ? @", оборван — взяты целые фрагменты" : @"");
    if (cut) {
        if (_delivered == deliveredBefore) {
            [self noteFailure:response];
        } else {
            _failures = 0;
        }
    } else {
        _failures = 0;
    }
    return ([_videoSegments count] > 0 || _videoInit != nil);
}
- (NSUInteger)delivered {
    return _delivered;
}
- (NSUInteger)received {
    return _received;
}
#pragma mark Забранное
- (NSData *)videoInit { return _videoInit; }
- (NSInteger)videoInitItag { return _videoInitItag; }
- (void)keepVideoInit:(NSData *)init itag:(NSInteger)itag {
    if ([init length] == 0 || itag <= 0) {
        return;
    }
    @synchronized (self) {
        if (_videoInits == nil) {
            _videoInits = [[NSMutableDictionary alloc] init];
        }
        [_videoInits setObject:init forKey:[NSNumber numberWithInteger:itag]];
    }
}
- (NSData *)videoInitForItag:(NSInteger)itag {
    @synchronized (self) {
        return [_videoInits objectForKey:[NSNumber numberWithInteger:itag]];
    }
}
- (NSInteger)videoSegmentItag:(NSInteger)sequence {
    @synchronized (self) {
        return [[_videoItags objectForKey:[NSNumber numberWithInteger:sequence]] integerValue];
    }
}
- (NSData *)audioInit { return _audioInit; }
- (NSData *)videoSegment:(NSInteger)sequence {
    id body = [_videoSegments objectForKey:[NSNumber numberWithInteger:sequence]];
    return [body isKindOfClass:[NSData class]] ? body : nil;
}
- (NSData *)audioSegment:(NSInteger)sequence {
    id body = [_audioSegments objectForKey:[NSNumber numberWithInteger:sequence]];
    return [body isKindOfClass:[NSData class]] ? body : nil;
}
- (int64_t)typicalSpanMs:(BOOL)isVideo {
    NSDictionary *times = isVideo ? _videoTimes : _audioTimes;
    int64_t sum = 0;
    NSInteger count = 0;
    for (NSArray *pair in [times allValues]) {
        if ([pair count] >= 2) {
            int64_t span = [[pair objectAtIndex:1] longLongValue];
            if (span > 0) {
                sum += span;
                count++;
            }
        }
    }
    if (count > 0) {
        return sum / count;
    }
    return isVideo ? 5000 : 10000;
}
- (NSTimeInterval)needAfter:(BOOL)isVideo {
    NSArray *runs = [self heldRuns:isVideo];
    if ([runs count] == 0) {
        return 0;
    }
    NSArray *held = _liveMode ? [runs lastObject] : [runs objectAtIndex:0];
    int64_t end = [[held objectAtIndex:3] longLongValue];
    int64_t tail = [[held objectAtIndex:4] longLongValue];
    if (end <= tail) {
        return (tail + [self typicalSpanMs:isVideo]) / 1000.0;
    }
    return end / 1000.0;
}
- (int64_t)liveHeadSequence {
    return _liveHeadSequence;
}
- (void)setLiveStartHint:(NSTimeInterval)seconds {
    _liveStartHint = seconds;
}
- (NSString *)base64Of:(NSData *)data {
    static const char *alphabet =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const uint8_t *bytes = (const uint8_t *)[data bytes];
    NSUInteger length = [data length];
    NSMutableString *out = [NSMutableString stringWithCapacity:(length + 2) / 3 * 4];
    for (NSUInteger at = 0; at < length; at += 3) {
        NSUInteger left = length - at;
        uint32_t block = (uint32_t)bytes[at] << 16;
        if (left > 1) {
            block |= (uint32_t)bytes[at + 1] << 8;
        }
        if (left > 2) {
            block |= (uint32_t)bytes[at + 2];
        }
        [out appendFormat:@"%c%c%c%c",
            alphabet[(block >> 18) & 0x3f],
            alphabet[(block >> 12) & 0x3f],
            (left > 1) ? alphabet[(block >> 6) & 0x3f] : '=',
            (left > 2) ? alphabet[block & 0x3f] : '='];
    }
    return out;
}
- (NSTimeInterval)liveLimitSeconds {
    return _liveSeekSeconds;
}
- (NSTimeInterval)liveLimitSeenAgo {
    if (_liveSeekSeenAt <= 0) {
        return 0;
    }
    return MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - _liveSeekSeenAt);
}
- (NSTimeInterval)typicalLiveSpan {
    NSTimeInterval span = [self typicalSpanMs:YES] / 1000.0;
    return (span > 0.5) ? span : 5.0;
}
- (NSTimeInterval)liveFilledSeconds {
    return _videoFilledMs > 0 ? (NSTimeInterval)_videoFilledMs / 1000.0 : 0.0;
}
- (BOOL)liveServerRefusing {
    if (!_liveMode || _liveRefusedSince <= 0) {
        return NO;
    }
    return [NSDate timeIntervalSinceReferenceDate] - _liveRefusedSince < 120.0;
}
- (NSTimeInterval)liveNextTime {
    NSTimeInterval video = [self needAfter:YES];
    NSTimeInterval audio = [self needAfter:NO];
    NSTimeInterval next;
    if (video <= 0) {
        next = audio;
    } else if (audio <= 0) {
        next = video;
    } else {
        next = MIN(video, audio);
    }
    NSTimeInterval servable = _liveSeekSeconds > 0
        ? _liveSeekSeconds : _liveHeadSeconds;
    if (servable > 0 && next > servable) {
        next = servable;
    }
    BOOL stale = (_lastDeliveryAt <= 0)
        || ([NSDate timeIntervalSinceReferenceDate] - _lastDeliveryAt > 15.0);
    if (_liveMode && stale && next > 0 && _liveHeadSeconds > next + 15.0) {
        NSTimeInterval limit = _liveSeekSeconds > 0
            ? _liveSeekSeconds : (_liveHeadSeconds - 10.0);
        NSTimeInterval from = MAX(next, _liveSkippedTo);
        NSTimeInterval edge = (_liveHeadSeconds - from > 60.0)
            ? MAX(0.0, limit - 10.0)
            : MIN(from + 15.0, MAX(0.0, limit - 10.0));
        if (edge > next) {
            if (_liveSkippedTo < edge) {
                _liveSkippedTo = edge;
                NSLog(@"[YouTube/Подача] Эфир: край ушёл на %.0f с вперёд — "
                      @"пропущенное не ждём, просим с %.0f с",
                      _liveHeadSeconds - next, edge);
            }
            return edge;
        }
    }
    return next;
}
- (BOOL)requestMoreFrom:(NSTimeInterval)playerTime {
    NSUInteger before = _delivered;
    [self sendVideo:_video audio:_audio fromMs:(int64_t)(playerTime * 1000.0)];
    return _delivered > before;
}
- (NSString *)reloadToken {
    return _needsReload ? _reloadToken : nil;
}
- (NSTimeInterval)timeIn:(NSDictionary *)times
                sequence:(NSInteger)sequence
                    part:(NSUInteger)part {
    NSArray *pair = [times objectForKey:[NSNumber numberWithInteger:sequence]];
    if ([pair count] <= part) {
        return 0;
    }
    return [[pair objectAtIndex:part] longLongValue] / 1000.0;
}
- (NSTimeInterval)videoSegmentStart:(NSInteger)sequence {
    return [self timeIn:_videoTimes sequence:sequence part:0];
}
- (NSTimeInterval)videoSegmentDuration:(NSInteger)sequence {
    return [self timeIn:_videoTimes sequence:sequence part:1];
}
- (NSTimeInterval)audioSegmentStart:(NSInteger)sequence {
    return [self timeIn:_audioTimes sequence:sequence part:0];
}
- (NSTimeInterval)audioSegmentDuration:(NSInteger)sequence {
    return [self timeIn:_audioTimes sequence:sequence part:1];
}
- (NSArray *)audioSequences {
    return [[_audioSegments allKeys] sortedArrayUsingSelector:@selector(compare:)];
}
- (NSArray *)videoSequences {
    return [[_videoSegments allKeys] sortedArrayUsingSelector:@selector(compare:)];
}
- (int64_t)backoffMs {
    return _backoffMs;
}
- (NSTimeInterval)backoff {
    return MIN(1.5, MAX(0.0, (double)_backoffMs / 1000.0));
}
- (void)resetCounters:(int64_t)startMs {
    if (!_liveMode) {
        _liveSeenSeq = 0;
        _liveSeenMs = 0;
    }
    _firstVideoSeq = 0;
    _firstAudioSeq = 0;
    _lastVideoSeq = 0;
    _lastAudioSeq = 0;
    if (_liveMode) {
        _videoFilledMs = MAX(_videoFilledMs, startMs);
        _audioFilledMs = MAX(_audioFilledMs, startMs);
    } else {
        _videoFilledMs = startMs;
        _audioFilledMs = startMs;
    }
    _rangeStartMs = startMs;
}
- (void)resetRunFrom:(int64_t)startMs {
    [self resetCounters:startMs];
}
- (void)rewindTo:(NSTimeInterval)seconds {
    [self resetRunFrom:(int64_t)(seconds * 1000.0)];
    NSLog(@"[YouTube/Подача] Возврат на %.0f с — перечень набранного очищен", seconds);
}
- (NSTimeInterval)startForSequence:(NSInteger)sequence average:(NSTimeInterval)average {
    NSTimeInterval known = [self videoSegmentStart:sequence];
    if (known > 0 || sequence == 1) {
        return known;
    }
    for (NSInteger back = 1; back <= 8; back++) {
        NSInteger n = sequence - back;
        if (n < 1) {
            break;
        }
        NSTimeInterval start = [self videoSegmentStart:n];
        NSTimeInterval length = [self videoSegmentDuration:n];
        if (length > 0) {
            return start + length + (NSTimeInterval)(back - 1) * average;
        }
    }
    return (NSTimeInterval)(sequence - 1) * average;
}
- (void)capStorage:(NSMutableDictionary *)storage keep:(NSUInteger)keep {
    if ([storage count] <= keep) {
        return;
    }
    NSArray *keys = [[storage allKeys] sortedArrayUsingSelector:@selector(compare:)];
    NSUInteger extra = [keys count] - keep;
    [storage removeObjectsForKeys:
        [keys subarrayWithRange:NSMakeRange(0, extra)]];
}
- (void)forgetBefore:(NSTimeInterval)seconds {
    [self forget:_videoSegments times:_videoTimes before:seconds];
    [self forget:_audioSegments times:_audioTimes before:seconds];
}
- (void)forget:(NSMutableDictionary *)storage
         times:(NSDictionary *)times
        before:(NSTimeInterval)seconds {
    NSMutableArray *gone = [NSMutableArray array];
    NSArray *stored;
    @synchronized (self) {
        stored = [storage allKeys];
    }
    for (NSNumber *key in stored) {
        NSArray *pair = [times objectForKey:key];
        if ([pair count] < 2) {
            continue;
        }
        NSTimeInterval end = ([[pair objectAtIndex:0] longLongValue] +
                              [[pair objectAtIndex:1] longLongValue]) / 1000.0;
        if (end < seconds) {
            [gone addObject:key];
        }
    }
    @synchronized (self) {
        [storage removeObjectsForKeys:gone];
    }
}
- (NSTimeInterval)bufferedSeconds {
    return (NSTimeInterval)_videoFilledMs / 1000.0;
}
- (NSInteger)videoSegmentCount { return _videoSegmentCount; }
- (NSString *)storageNote {
    NSUInteger videoBytes = 0;
    NSUInteger audioBytes = 0;
    NSUInteger videoCount = 0;
    NSUInteger audioCount = 0;
    @synchronized (self) {
        for (NSData *body in [_videoSegments allValues]) {
            videoBytes += [body length];
        }
        for (NSData *body in [_audioSegments allValues]) {
            audioBytes += [body length];
        }
        videoCount = [_videoSegments count];
        audioCount = [_audioSegments count];
    }
    return [NSString stringWithFormat:@"видео %lu фр. %.1f МБ, звук %lu фр. %.1f МБ",
            (unsigned long)videoCount, videoBytes / 1048576.0,
            (unsigned long)audioCount, audioBytes / 1048576.0];
}
- (NSTimeInterval)duration { return _duration; }
@end
