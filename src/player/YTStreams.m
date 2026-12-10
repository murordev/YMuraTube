#import "YTStreams.h"
#import <sys/sysctl.h>
#import "YTJson.h"
#import "YTApi.h"
#import "YTNSig.h"
#import "YTPoToken.h"
#import "YTSabr.h"
#import "YTSettings.h"
NSString *const YTSabrLostNotification = @"YTSabrLost";
NSString *const YTSabrPinRefusedNotification = @"YTSabrPinRefused";
static NSInteger YTCanonicalTier(NSInteger raw) {
    if (raw <= 0) {
        return raw;
    }
    static const NSInteger steps[] = {144, 240, 360, 480, 720, 1080, 1440, 2160, 4320};
    for (NSUInteger i = 0; i < sizeof(steps) / sizeof(steps[0]); i++) {
        NSInteger step = steps[i];
        NSInteger gap = raw > step ? raw - step : step - raw;
        if (gap * 8 <= step) {
            return step;
        }
    }
    return raw;
}
static NSInteger YTTierFromLabel(NSString *label) {
    if ([label length] == 0) {
        return 0;
    }
    NSInteger tier = 0;
    NSUInteger at = 0;
    while (at < [label length]) {
        unichar letter = [label characterAtIndex:at];
        if (letter < '0' || letter > '9') {
            break;
        }
        tier = tier * 10 + (letter - '0');
        at++;
    }
    return (tier >= 100 && tier <= 4320) ? tier : 0;
}
@implementation YTFormat
- (NSInteger)qualityTier {
    NSInteger named = YTTierFromLabel(_qualityLabel);
    if (named > 0) {
        return named;
    }
    if (_width > 0 && _height > 0) {
        return YTCanonicalTier(MIN(_width, _height));
    }
    return YTCanonicalTier(_height > 0 ? _height : _width);
}
- (BOOL)isH264 {
    NSString *mime = [_mimeType lowercaseString];
    return mime != nil && [mime rangeOfString:@"avc1"].location != NSNotFound;
}
@end
@implementation YTStreams
+ (NSString *)rangeField:(NSDictionary *)format key:(NSString *)key edge:(NSString *)edge {
    return [YTJson textIn:[YTJson objectIn:format key:key] key:edge];
}
+ (NSString *)audioTrackField:(NSDictionary *)format key:(NSString *)key {
    return [YTJson textIn:[YTJson objectIn:format key:@"audioTrack"] key:key];
}
+ (NSString *)signatureNote:(NSString *)url {
    NSMutableString *note = [NSMutableString string];
    for (NSString *name in [NSArray arrayWithObjects:@"c", @"ip", nil]) {
        NSRange found = [url rangeOfString:
            [NSString stringWithFormat:@"&%@=", name]];
        if (found.location == NSNotFound) {
            continue;
        }
        NSString *tail = [url substringFromIndex:NSMaxRange(found)];
        NSRange stop = [tail rangeOfString:@"&"];
        if (stop.location != NSNotFound) {
            tail = [tail substringToIndex:stop.location];
        }
        [note appendFormat:@"%@%@=%@", [note length] > 0 ? @", " : @" (", name, tail];
    }
    if ([note length] > 0) {
        [note appendString:@")"];
    }
    return note;
}
+ (YTSabrFormat *)sabrFormatFrom:(NSDictionary *)format {
    YTSabrFormat *result = [YTSabrFormat formatWithItag:
        [YTJson intIn:format key:@"itag"]
                                           lastModified:
        (uint64_t)[[YTJson textIn:format key:@"lastModified"] longLongValue]];
    result.xtags = [YTJson textIn:format key:@"xtags"];
    result.height = [self tierIn:format];
    return result;
}
+ (NSInteger)tierIn:(NSDictionary *)format {
    NSInteger named = YTTierFromLabel([YTJson textIn:format key:@"qualityLabel"]);
    if (named > 0) {
        return named;
    }
    NSInteger width = [YTJson intIn:format key:@"width"];
    NSInteger height = [YTJson intIn:format key:@"height"];
    if (width > 0 && height > 0) {
        return YTCanonicalTier(MIN(width, height));
    }
    return YTCanonicalTier(height > 0 ? height : width);
}
+ (NSString *)marksIn:(NSDictionary *)format {
    NSString *tags = [YTJson textIn:format key:@"xtags"];
    if ([tags length] == 0) {
        return @"";
    }
    NSData *raw = [YTSabr dataFromBase64Url:tags];
    if ([raw length] == 0) {
        return @"";
    }
    NSString *text = [[NSString alloc] initWithData:raw
                                           encoding:NSISOLatin1StringEncoding];
    return text ?: @"";
}
+ (BOOL)isOriginalTrack:(NSDictionary *)format {
    NSString *marks = [self marksIn:format];
    if ([marks rangeOfString:@"acont"].location != NSNotFound) {
        return [marks rangeOfString:@"original"].location != NSNotFound;
    }
    NSString *name = [self audioTrackField:format key:@"displayName"];
    if ([name length] == 0) {
        return NO;
    }
    return [name rangeOfString:@"ориг" options:NSCaseInsensitiveSearch].location != NSNotFound
        || [name rangeOfString:@"original" options:NSCaseInsensitiveSearch].location != NSNotFound;
}
+ (BOOL)isAutoDubbedTrack:(NSDictionary *)format {
    NSString *marks = [self marksIn:format];
    if ([marks rangeOfString:@"dubbed-auto"].location != NSNotFound) {
        return YES;
    }
    if ([marks rangeOfString:@"acont"].location != NSNotFound) {
        return NO;
    }
    NSString *name = [self audioTrackField:format key:@"displayName"];
    return [name rangeOfString:@"auto" options:NSCaseInsensitiveSearch].location != NSNotFound
        || [name rangeOfString:@"автомат" options:NSCaseInsensitiveSearch].location != NSNotFound;
}
+ (NSString *)languageOfTrack:(NSDictionary *)format {
    NSString *identifier = [self audioTrackField:format key:@"id"];
    NSRange dot = [identifier rangeOfString:@"."];
    NSString *code = (dot.location != NSNotFound)
        ? [identifier substringToIndex:dot.location] : @"";
    if ([code length] == 0) {
        NSString *marks = [self marksIn:format];
        NSRange at = [marks rangeOfString:@"lang="];
        if (at.location == NSNotFound) {
            return @"";
        }
        NSUInteger from = at.location + at.length;
        NSUInteger to = from;
        while (to < [marks length]) {
            unichar letter = [marks characterAtIndex:to];
            BOOL alpha = (letter >= 'a' && letter <= 'z')
                      || (letter >= 'A' && letter <= 'Z');
            if (!alpha && letter != '-') {
                break;
            }
            to++;
        }
        code = [marks substringWithRange:NSMakeRange(from, to - from)];
    }
    return [self shortLanguage:code];
}
+ (NSString *)shortLanguage:(NSString *)code {
    NSRange dash = [code rangeOfString:@"-"];
    if (dash.location != NSNotFound) {
        code = [code substringToIndex:dash.location];
    }
    return [code lowercaseString];
}
+ (NSArray *)trackFactsIn:(NSArray *)rawFormats {
    NSMutableArray *facts = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *format in rawFormats) {
        if (![format isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSString *identifier = [self audioTrackField:format key:@"id"];
        if ([identifier length] == 0 || [seen containsObject:identifier]) {
            continue;
        }
        [seen addObject:identifier];
        [facts addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            identifier, @"id",
            [self languageOfTrack:format], @"lang",
            [NSNumber numberWithBool:[self isOriginalTrack:format]], @"original",
            [NSNumber numberWithBool:[self isAutoDubbedTrack:format]], @"auto",
            [NSNumber numberWithBool:[self isCompressedTrack:format]], @"drc",
            nil]];
    }
    return facts;
}
+ (NSArray *)trackFactsInFormats:(NSArray *)formats {
    NSMutableArray *facts = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (YTFormat *format in formats) {
        NSString *identifier = format.audioTrackId;
        if ([identifier length] == 0 || [seen containsObject:identifier]) {
            continue;
        }
        [seen addObject:identifier];
        [facts addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            identifier, @"id",
            format.audioLanguage ?: @"", @"lang",
            [NSNumber numberWithBool:format.audioIsOriginal], @"original",
            [NSNumber numberWithBool:format.audioIsAutoDubbed], @"auto",
            [NSNumber numberWithBool:format.audioIsCompressed], @"drc",
            nil]];
    }
    return facts;
}
+ (NSString *)pickTrackForMode:(NSInteger)mode among:(NSArray *)facts {
    if ([facts count] < 2) {
        return nil;
    }
    NSString *want = [self shortLanguage:[YTApi hl]];
    BOOL byDevice = (mode == YTAudioLanguageDeviceAuthored
                  || mode == YTAudioLanguageDeviceAny);
    for (NSUInteger pass = 0; byDevice && [want length] > 0 && pass < 3; pass++) {
        if (pass == 2 && mode != YTAudioLanguageDeviceAny) {
            break;
        }
        for (NSDictionary *track in facts) {
            if (![want isEqualToString:[track objectForKey:@"lang"]]) {
                continue;
            }
            if ([[track objectForKey:@"drc"] boolValue]) {
                continue;
            }
            BOOL original = [[track objectForKey:@"original"] boolValue];
            BOOL automatic = [[track objectForKey:@"auto"] boolValue];
            BOOL fits = (pass == 0) ? original
                      : (pass == 1) ? !automatic : YES;
            if (fits) {
                return [track objectForKey:@"id"];
            }
        }
    }
    for (NSDictionary *track in facts) {
        if ([[track objectForKey:@"original"] boolValue]
            && ![[track objectForKey:@"drc"] boolValue]) {
            return [track objectForKey:@"id"];
        }
    }
    return nil;
}
+ (NSArray *)rawFormatsIn:(NSDictionary *)playerResponse {
    return [YTJson arrayIn:[YTJson objectIn:playerResponse key:@"streamingData"]
                       key:@"adaptiveFormats"];
}
+ (NSString *)trackIdForMode:(NSInteger)mode in:(NSArray *)rawFormats {
    return [self pickTrackForMode:mode among:[self trackFactsIn:rawFormats]];
}
+ (NSString *)trackIdForMode:(NSInteger)mode inFormats:(NSArray *)formats {
    return [self pickTrackForMode:mode among:[self trackFactsInFormats:formats]];
}
+ (BOOL)isCompressedTrack:(NSDictionary *)format {
    return [[self marksIn:format] rangeOfString:@"drc"].location != NSNotFound;
}
+ (BOOL)hasOriginalTrackIn:(NSArray *)formats {
    for (NSDictionary *format in formats) {
        if ([YTJson objectIn:format key:@"audioTrack"] == nil) {
            continue;
        }
        if ([self isOriginalTrack:format]) {
            return YES;
        }
    }
    return NO;
}
+ (BOOL)isDefaultTrack:(NSDictionary *)format {
    NSDictionary *track = [YTJson objectIn:format key:@"audioTrack"];
    if (track == nil) {
        return YES;
    }
    id value = [track objectForKey:@"audioIsDefault"];
    return [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}
static YTSabr *_lastSabr = nil;
static NSTimeInterval _sabrLiveStart = 0;
static YTSabr *_sabrLiveFrom = nil;
+ (YTSabr *)lastSabr {
    return _lastSabr;
}
static BOOL _slowDevice = NO;
static NSInteger _sabrCap = NSIntegerMax;
static NSString *_sabrTrack = nil;
static BOOL _sabrExact = NO;
static NSMutableDictionary *_tierFrames;
static NSMutableDictionary *_itagFrames;
static NSArray *_sixtyOnlyTiers;
static NSArray *_lastSabrHeights = nil;
static NSArray *_lastSabrTracks = nil;
static NSMutableDictionary *_sabrTiers = nil;
static NSTimeInterval _lastRenew = 0;
static NSInteger _renewFailures = 0;
+ (void)giveUpOnSabr {
    _renewFailures++;
    if (_renewFailures < 3) {
        return;
    }
    NSLog(@"[YouTube/Подача] Обновиться не удалось трижды — подача потеряна");
    [[NSNotificationCenter defaultCenter] postNotificationName:YTSabrLostNotification
                                                        object:nil];
}
+ (NSString *)sabrUrlIn:(NSDictionary *)playerResponse {
    return [YTJson textIn:[YTJson objectIn:playerResponse key:@"streamingData"]
                      key:@"serverAbrStreamingUrl"];
}
+ (NSString *)sabrConfigIn:(NSDictionary *)playerResponse {
    return [YTJson textIn:
        [YTJson objectIn:[YTJson objectIn:
            [YTJson objectIn:playerResponse key:@"playerConfig"]
                key:@"mediaCommonConfig"]
            key:@"mediaUstreamerRequestConfig"]
        key:@"videoPlaybackUstreamerConfig"];
}
+ (BOOL)renewSabr:(YTSabr *)sabr {
    if (sabr == nil || ![sabr needsReload]) {
        return NO;
    }
    if (_renewFailures >= 3) {
        return NO;
    }
    @synchronized ([YTStreams class]) {
        if (![sabr needsReload]) {
            return YES;
        }
        NSTimeInterval now = CFAbsoluteTimeGetCurrent();
        if (_lastRenew > 0 && now - _lastRenew < 3.0) {
            return NO;
        }
        _lastRenew = now;
        NSString *token = [sabr reloadToken];
        NSString *videoId = [sabr videoId];
        NSLog(@"[YouTube/Подача] Обновляем подачу на ходу: %@",
              [token length] > 0
                  ? [NSString stringWithFormat:@"токен %lu знаков",
                        (unsigned long)[token length]]
                  : @"токена сервер не дал, спросим по-обычному");
        NSDictionary *fresh = [YTApi refreshedPlayerResponse:videoId reloadToken:token];
        if (fresh == nil) {
            NSLog(@"[YouTube/Подача] Перезапрос на ходу не удался");
            [self giveUpOnSabr];
            return NO;
        }
        NSString *url = [self sabrUrlIn:fresh];
        NSString *config = [self sabrConfigIn:fresh];
        if ([url length] == 0 || [config length] == 0) {
            NSLog(@"[YouTube/Подача] Перезапрос по токену пуст — спросим "
                  @"ответ обычным путём");
            NSDictionary *plain = [YTApi playerResponse:videoId];
            if (plain != nil) {
                url = [self sabrUrlIn:plain];
                config = [self sabrConfigIn:plain];
            }
        }
        if ([url length] == 0 || [config length] == 0) {
            NSLog(@"[YouTube/Подача] В свежем ответе нет ни %@ — играть нечем",
                  ([url length] == 0 && [config length] == 0)
                      ? @"адреса, ни настроек"
                      : (([url length] == 0) ? @"адреса" : @"настроек"));
            [self giveUpOnSabr];
            return NO;
        }
        [sabr adoptUrl:url config:[YTSabr dataFromBase64Url:config]];
        _renewFailures = 0;
        NSLog(@"[YouTube/Подача] Свежие адрес и настройки поставлены — "
              @"продолжаем с того же места");
        return YES;
    }
}
+ (void)probeSabr:(NSDictionary *)playerResponse {
    for (NSInteger attempt = 0; attempt < 2; attempt++) {
        NSString *token = [self trySabr:playerResponse];
        if ([token length] == 0) {
            return;
        }
        NSString *videoId = [YTJson textIn:
            [YTJson objectIn:playerResponse key:@"videoDetails"] key:@"videoId"];
        NSDictionary *fresh = [YTApi refreshedPlayerResponse:videoId reloadToken:token];
        if (fresh == nil) {
            NSLog(@"[YouTube/Подача] Перезапрос не удался");
            return;
        }
        NSLog(@"[YouTube/Подача] Ответ /player взят заново по токену");
        playerResponse = fresh;
    }
}
+ (NSString *)trySabr:(NSDictionary *)playerResponse {
    NSDictionary *streaming = [YTJson objectIn:playerResponse key:@"streamingData"];
    NSString *url = [YTJson textIn:streaming key:@"serverAbrStreamingUrl"];
    NSString *config = [YTJson textIn:
        [YTJson objectIn:[YTJson objectIn:
            [YTJson objectIn:playerResponse key:@"playerConfig"]
                key:@"mediaCommonConfig"]
            key:@"mediaUstreamerRequestConfig"]
        key:@"videoPlaybackUstreamerConfig"];
    if ([url length] == 0 || [config length] == 0) {
        NSLog(@"[YouTube/Подача] Нечем начать: %@%@",
              [url length] == 0 ? @"нет адреса" : @"",
              [config length] == 0 ? @" нет настроек" : @"");
        return nil;
    }
    NSDictionary *video = nil;
    NSDictionary *lowest = nil;
    NSDictionary *audio = nil;
    for (NSDictionary *format in [YTJson arrayIn:streaming key:@"adaptiveFormats"]) {
        NSString *mime = [YTJson textIn:format key:@"mimeType"];
        if ([mime rangeOfString:@"avc1"].location != NSNotFound) {
            NSInteger tier = [self tierIn:format];
            if (tier <= 0) {
                continue;
            }
            if ([self prefersThirtyFrames] && [YTJson intIn:format key:@"fps"] > 31) {
                continue;
            }
            NSInteger frames = [YTJson intIn:format key:@"fps"];
            BOOL better = (video == nil)
                || (tier > [self tierIn:video])
                || (tier == [self tierIn:video] &&
                    frames > [YTJson intIn:video key:@"fps"]);
            if (tier <= _sabrCap && better) {
                video = format;
            }
            if (lowest == nil || tier < [self tierIn:lowest]) {
                lowest = format;
            }
        } else if ([mime rangeOfString:@"mp4a"].location != NSNotFound) {
            if (audio == nil ||
                ([self isDefaultTrack:format] && ![self isDefaultTrack:audio])) {
                audio = format;
            }
        }
    }
    if (video == nil) {
        video = lowest;
    }
    if (video == nil || audio == nil) {
        NSLog(@"[YouTube/Подача] Подходящих дорожек нет");
        return nil;
    }
    NSString *videoId = [YTJson textIn:
        [YTJson objectIn:playerResponse key:@"videoDetails"] key:@"videoId"];
    NSLog(@"[YouTube/Подача] Пробуем: видео itag %ld (%ldp, %ld кадр/с), звук itag %ld, "
          @"потолок %@",
          (long)[YTJson intIn:video key:@"itag"],
          (long)[self tierIn:video],
          (long)[YTJson intIn:video key:@"fps"],
          (long)[YTJson intIn:audio key:@"itag"],
          _sabrCap == NSIntegerMax
              ? @"нет"
              : [NSString stringWithFormat:@"%ldp", (long)_sabrCap]);
    YTSabr *sabr = [[YTSabr alloc] initWithUrl:url
                                        config:[YTSabr dataFromBase64Url:config]
                                       videoId:videoId
                                       poToken:[[YTPoToken shared] tokenFor:videoId]];
    [sabr setWantedHeight:_sabrExact ? [self tierIn:video] : 0];
    NSMutableArray *allVideo = [NSMutableArray array];
    NSMutableArray *everyVideo = [NSMutableArray array];
    NSMutableArray *everyAudio = [NSMutableArray array];
    NSMutableArray *allAudio = [NSMutableArray array];
    NSMutableSet *tiers = [NSMutableSet set];
    NSMutableArray *tracks = [NSMutableArray array];
    NSMutableSet *seenTracks = [NSMutableSet set];
    _sabrTiers = [NSMutableDictionary dictionary];
    BOOL nativeVoice = [self hasOriginalTrackIn:
        [YTJson arrayIn:streaming key:@"adaptiveFormats"]];
    NSString *byLanguage = ([_sabrTrack length] > 0) ? _sabrTrack
        : [self trackIdForMode:[YTSettings playbackAudioLanguage]
                            in:[YTJson arrayIn:streaming key:@"adaptiveFormats"]];
    if ([byLanguage length] > 0 && [_sabrTrack length] == 0) {
        NSLog(@"[YouTube/Подача] Язык звука по настройке: дорожка %@", byLanguage);
    }
    NSMutableArray *ladder = [NSMutableArray array];
    for (NSDictionary *format in [YTJson arrayIn:streaming key:@"adaptiveFormats"]) {
        NSString *mime = [YTJson textIn:format key:@"mimeType"];
        if ([mime rangeOfString:@"avc1"].location != NSNotFound) {
            NSInteger tier = [self tierIn:format];
            [ladder addObject:[NSArray arrayWithObjects:
                [NSNumber numberWithInteger:tier],
                [NSNumber numberWithInteger:[YTJson intIn:format key:@"fps"]], nil]];
            if ([self prefersThirtyFrames] && [YTJson intIn:format key:@"fps"] > 31) {
                continue;
            }
            if (tier > 0) {
                [tiers addObject:[NSNumber numberWithInteger:tier]];
                [_sabrTiers setObject:[NSNumber numberWithInteger:tier]
                               forKey:[NSNumber numberWithInteger:
                                          [YTJson intIn:format key:@"itag"]]];
                if (_itagFrames == nil) {
                    _itagFrames = [NSMutableDictionary dictionary];
                }
                [_itagFrames setObject:[NSNumber numberWithInteger:
                                           [YTJson intIn:format key:@"fps"]]
                                forKey:[NSNumber numberWithInteger:
                                           [YTJson intIn:format key:@"itag"]]];
            }
            if (tier <= _sabrCap) {
                [allVideo addObject:[self sabrFormatFrom:format]];
            }
            [everyVideo addObject:[self sabrFormatFrom:format]];
        } else if ([mime rangeOfString:@"mp4a"].location != NSNotFound) {
            NSDictionary *track = [YTJson objectIn:format key:@"audioTrack"];
            NSString *identifier = [YTJson textIn:track key:@"id"];
            if ([identifier length] > 0 && ![seenTracks containsObject:identifier]) {
                [seenTracks addObject:identifier];
                [tracks addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                    identifier, @"id",
                    [YTJson textIn:track key:@"displayName"] ?: identifier, @"title",
                    [NSNumber numberWithBool:([byLanguage length] > 0
                        ? [identifier isEqualToString:byLanguage]
                        : (nativeVoice ? [self isOriginalTrack:format]
                                       : [self isDefaultTrack:format]))], @"default",
                    nil]];
            }
            BOOL wanted;
            if ([byLanguage length] > 0) {
                wanted = [identifier isEqualToString:byLanguage];
            } else if (nativeVoice) {
                wanted = [self isOriginalTrack:format]
                      && ![self isCompressedTrack:format];
            } else {
                wanted = [self isDefaultTrack:format];
            }
            if (wanted || [identifier length] == 0) {
                [allAudio addObject:[self sabrFormatFrom:format]];
            }
            [everyAudio addObject:[self sabrFormatFrom:format]];
        }
    }
    [self rememberLadder:ladder];
    _lastSabrHeights = [[tiers allObjects]
        sortedArrayUsingSelector:@selector(compare:)];
    _lastSabrTracks = ([tracks count] > 1) ? tracks : [NSArray array];
    if ([allVideo count] == 0) {
        NSLog(@"[YouTube/Потоки] Ниже %ldp дорожек нет — берём ближайшее",
              (long)_sabrCap);
        [allVideo addObjectsFromArray:everyVideo];
    }
    if ([allAudio count] == 0) {
        NSLog(@"[YouTube/Потоки] Отбор не оставил звука — берём что есть");
        [allAudio addObjectsFromArray:everyAudio];
    }
    NSDictionary *about = [YTJson objectIn:playerResponse key:@"videoDetails"];
    sabr.liveMode = [YTJson boolIn:about key:@"isLive"]
                 || [YTJson boolIn:about key:@"isLiveNow"];
    sabr.portraitFrame = ([YTJson intIn:video key:@"width"] > 0 &&
                          [YTJson intIn:video key:@"height"] >
                          [YTJson intIn:video key:@"width"]);
    [sabr setAvailableVideo:allVideo audio:allAudio];
    if (_sabrExact && !sabr.liveMode) {
        [sabr pinVideo:[self sabrFormatFrom:video] hard:YES];
    }
    NSLog(@"[YouTube/Подача] В предпочтениях: видео %lu, звука %lu, "
          @"кадров не выше %ld",
          (unsigned long)[allVideo count], (unsigned long)[allAudio count],
          (long)([self prefersThirtyFrames] ? 30 : 60));
    if (_sabrLiveStart > 0 && sabr.liveMode) {
        [sabr setLiveStartHint:_sabrLiveStart];
    }
    if (sabr.liveMode) {
        [sabr adoptLiveProgressFrom:_sabrLiveFrom];
    }
    if ([sabr requestVideo:[self sabrFormatFrom:video]
                     audio:[self sabrFormatFrom:audio]
                    fromMs:0]) {
        NSLog(@"[YouTube/Подача] Получилось: заголовок видео %lu байт, "
              @"первый фрагмент %lu байт, всего фрагментов %ld, %.0f с",
              (unsigned long)[[sabr videoInit] length],
              (unsigned long)[[sabr videoSegment:1] length],
              (long)[sabr videoSegmentCount], [sabr duration]);
        _lastSabr = sabr;
        return nil;
    }
    return [sabr reloadToken];
}
+ (void)setNextSabrLiveFrom:(YTSabr *)sabr {
    _sabrLiveFrom = sabr;
}
+ (void)setNextSabrLiveStart:(NSTimeInterval)seconds {
    _sabrLiveStart = MAX(0.0, seconds);
}
+ (YTSabr *)sabrFor:(NSDictionary *)playerResponse
          maxHeight:(NSInteger)maxHeight
         audioTrack:(NSString *)trackId {
    return [self sabrFor:playerResponse
               maxHeight:maxHeight
              audioTrack:trackId
                   exact:NO];
}
+ (YTSabr *)sabrFor:(NSDictionary *)playerResponse
          maxHeight:(NSInteger)maxHeight
         audioTrack:(NSString *)trackId
              exact:(BOOL)exact {
    _lastSabr = nil;
    _sabrCap = (maxHeight > 0) ? maxHeight : NSIntegerMax;
    _sabrTrack = [trackId copy];
    _sabrExact = exact;
    _renewFailures = 0;
    _lastRenew = 0;
    [self probeSabr:playerResponse];
    _sabrLiveStart = 0;
    _sabrLiveFrom = nil;
    if (_lastSabr == nil || [_lastSabr videoInit] == nil) {
        return nil;
    }
    return _lastSabr;
}
+ (YTSabr *)detachedSabrFor:(NSDictionary *)playerResponse
                  maxHeight:(NSInteger)maxHeight {
    return [self detachedSabrFor:playerResponse maxHeight:maxHeight audioTrack:nil];
}
+ (YTSabr *)detachedSabrFor:(NSDictionary *)playerResponse
                  maxHeight:(NSInteger)maxHeight
                 audioTrack:(NSString *)trackId {
    @synchronized ([YTStreams class]) {
        YTSabr *keepSabr = _lastSabr;
        NSArray *keepHeights = _lastSabrHeights;
        NSArray *keepTracks = _lastSabrTracks;
        NSMutableDictionary *keepTiers = _sabrTiers;
        NSInteger keepCap = _sabrCap;
        NSString *keepTrack = _sabrTrack;
        BOOL keepExact = _sabrExact;
        YTSabr *fresh = [self sabrFor:playerResponse
                            maxHeight:maxHeight
                           audioTrack:trackId
                                exact:YES];
        _lastSabr = keepSabr;
        _lastSabrHeights = keepHeights;
        _lastSabrTracks = keepTracks;
        _sabrTiers = keepTiers;
        _sabrCap = keepCap;
        _sabrTrack = keepTrack;
        _sabrExact = keepExact;
        return fresh;
    }
}
+ (NSArray *)sabrHeights {
    return _lastSabrHeights ?: [NSArray array];
}
+ (NSInteger)sabrPlayingHeight {
    NSInteger itag = [_lastSabr playingItag];
    if (itag <= 0) {
        return 0;
    }
    NSNumber *tier = [_sabrTiers objectForKey:[NSNumber numberWithInteger:itag]];
    return [tier integerValue];
}
+ (NSArray *)sabrAudioTracks {
    return _lastSabrTracks ?: [NSArray array];
}
+ (NSArray *)audioTracksIn:(NSArray *)formats {
    NSMutableArray *tracks = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSString *wanted = [self trackIdForMode:[YTSettings playbackAudioLanguage]
                                  inFormats:formats];
    BOOL nativeVoice = NO;
    for (YTFormat *format in formats) {
        if (format.hasAudio && !format.hasVideo && format.audioIsOriginal) {
            nativeVoice = YES;
            break;
        }
    }
    for (YTFormat *format in formats) {
        if (!format.hasAudio || format.hasVideo) {
            continue;
        }
        NSString *identifier = format.audioTrackId;
        if ([identifier length] == 0 || [seen containsObject:identifier]) {
            continue;
        }
        [seen addObject:identifier];
        [tracks addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            identifier, @"id",
            format.audioTrackName ?: identifier, @"title",
            [NSNumber numberWithBool:([wanted length] > 0
                ? [identifier isEqualToString:wanted]
                : (nativeVoice ? format.audioIsOriginal
                               : format.audioIsDefault))], @"default",
            nil]];
    }
    return tracks;
}
+ (NSTimeInterval)lengthIn:(NSDictionary *)playerResponse {
    NSString *seconds = [YTJson textIn:
        [YTJson objectIn:playerResponse key:@"videoDetails"] key:@"lengthSeconds"];
    return (NSTimeInterval)[seconds doubleValue];
}
+ (NSString *)progressiveUrlIn:(NSDictionary *)playerResponse {
    NSDictionary *streaming = [YTJson objectIn:playerResponse key:@"streamingData"];
    NSString *poToken = [[YTPoToken shared] tokenFor:[YTApi streamBinding]];
    NSString *best = nil;
    NSInteger bestHeight = -1;
    for (NSDictionary *format in [YTJson arrayIn:streaming key:@"formats"]) {
        NSString *url = [YTJson textIn:format key:@"url"];
        NSString *mime = [YTJson textIn:format key:@"mimeType"];
        if ([url length] == 0 || [mime rangeOfString:@"video/mp4"].location == NSNotFound) {
            continue;
        }
        BOOL hasAudio = [mime rangeOfString:@"mp4a"].location != NSNotFound
            || [format objectForKey:@"audioChannels"] != nil;
        if (!hasAudio) {
            continue;
        }
        NSInteger height = [YTJson intIn:format key:@"height"];
        if (height > bestHeight) {
            bestHeight = height;
            best = url;
        }
    }
    if ([best length] == 0) {
        return nil;
    }
    if ([poToken length] > 0 && [best rangeOfString:@"&pot="].location == NSNotFound) {
        best = [best stringByAppendingFormat:@"&pot=%@", poToken];
    }
    best = [[YTNSig shared] fixUrl:best];
    NSLog(@"[YouTube/Потоки] Склеенный поток %ldp%@", (long)bestHeight,
          [self signatureNote:best]);
    return best;
}
+ (NSArray *)formatsFrom:(NSDictionary *)playerResponse {
    NSDictionary *streaming = [YTJson objectIn:playerResponse key:@"streamingData"];
    NSArray *adaptive = [YTJson arrayIn:streaming key:@"adaptiveFormats"];
    NSString *poToken = [[YTPoToken shared] tokenFor:[YTApi streamBinding]];
    if ([poToken length] > 0) {
        NSLog(@"[YouTube/Потоки] Адреса с PO-токеном сеанса (%lu знаков)",
              (unsigned long)[poToken length]);
    } else {
        NSLog(@"[YouTube/Потоки] Адреса без PO-токена — клиент его не просил");
    }
    NSMutableArray *result = [NSMutableArray array];
    for (id value in adaptive) {
        if (![value isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSDictionary *format = value;
        NSString *url = [YTJson textIn:format key:@"url"];
        if ([url length] == 0) {
            continue;
        }
        NSString *mime = [YTJson stringIn:format key:@"mimeType" fallback:@""];
        NSString *mimeLower = [mime lowercaseString];
        YTFormat *entry = [[YTFormat alloc] init];
        if ([poToken length] > 0 && [url rangeOfString:@"&pot="].location == NSNotFound) {
            url = [url stringByAppendingFormat:@"&pot=%@", poToken];
        }
        url = [[YTNSig shared] fixUrl:url];
        entry.url = url;
        entry.width = [YTJson intIn:format key:@"width"];
        entry.height = [YTJson intIn:format key:@"height"];
        entry.mimeType = mime;
        entry.itag = [YTJson intIn:format key:@"itag"];
        entry.fps = [YTJson intIn:format key:@"fps"];
        entry.qualityLabel = [YTJson textIn:format key:@"qualityLabel"];
        entry.bitrate = [YTJson intIn:format key:@"bitrate"];
        entry.averageBitrate = [YTJson intIn:format key:@"averageBitrate"];
        entry.contentLength =
            [[YTJson stringIn:format key:@"contentLength"] longLongValue];
        entry.initialRangeStart = [self rangeField:format key:@"initRange" edge:@"start"];
        entry.initialRangeEnd = [self rangeField:format key:@"initRange" edge:@"end"];
        entry.indexRangeStart = [self rangeField:format key:@"indexRange" edge:@"start"];
        entry.indexRangeEnd = [self rangeField:format key:@"indexRange" edge:@"end"];
        entry.hasAudio = [mimeLower rangeOfString:@"audio"].location != NSNotFound
                      || [format objectForKey:@"audioChannels"] != nil;
        entry.hasVideo = [mimeLower rangeOfString:@"video"].location != NSNotFound
                      || [format objectForKey:@"width"] != nil;
        entry.audioTrackId = [self audioTrackField:format key:@"id"];
        entry.audioTrackName = [self audioTrackField:format key:@"displayName"];
        entry.audioIsDefault = [YTJson boolIn:[YTJson objectIn:format key:@"audioTrack"]
                                          key:@"audioIsDefault"];
        entry.audioIsOriginal = [self isOriginalTrack:format];
        entry.audioIsCompressed = [self isCompressedTrack:format];
        entry.audioIsAutoDubbed = [self isAutoDubbedTrack:format];
        entry.audioLanguage = [self languageOfTrack:format];
        [result addObject:entry];
    }
    NSMutableString *summary = [NSMutableString string];
    for (YTFormat *format in result) {
        [summary appendFormat:@"%ld:%ldp%@ ", (long)format.itag, (long)format.height,
            [format isH264] ? @"" : @"(не H.264)"];
    }
    NSLog(@"[YouTube/Потоки] Разобрано дорожек: %lu — %@",
          (unsigned long)[result count],
          [summary length] > 0 ? summary : @"пусто");
    return result;
}
+ (NSArray *)heightsInResponse:(NSDictionary *)playerResponse {
    NSDictionary *streaming = [YTJson objectIn:playerResponse key:@"streamingData"];
    NSMutableSet *tiers = [NSMutableSet set];
    for (id value in [YTJson arrayIn:streaming key:@"adaptiveFormats"]) {
        if (![value isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSDictionary *format = value;
        NSString *mime = [[YTJson stringIn:format key:@"mimeType" fallback:@""]
            lowercaseString];
        if ([mime rangeOfString:@"video"].location == NSNotFound ||
            [mime rangeOfString:@"avc1"].location == NSNotFound) {
            continue;
        }
        NSInteger tier = [self tierIn:format];
        if (tier > 0) {
            [tiers addObject:[NSNumber numberWithInteger:tier]];
        }
    }
    return [[tiers allObjects] sortedArrayUsingSelector:@selector(compare:)];
}
+ (NSArray *)heightsIn:(NSArray *)formats {
    NSMutableSet *tiers = [NSMutableSet set];
    NSMutableArray *ladder = [NSMutableArray array];
    BOOL thirty = [self prefersThirtyFrames];
    for (YTFormat *format in formats) {
        if (!format.hasVideo || format.hasAudio || ![format isH264]) {
            continue;
        }
        NSInteger tier = [format qualityTier];
        if (tier <= 0) {
            continue;
        }
        [ladder addObject:[NSArray arrayWithObjects:
            [NSNumber numberWithInteger:tier],
            [NSNumber numberWithInteger:format.fps], nil]];
        if (thirty && format.fps > 31) {
            continue;
        }
        [tiers addObject:[NSNumber numberWithInteger:tier]];
    }
    [self rememberLadder:ladder];
    if ([tiers count] == 0) {
        for (NSArray *pair in ladder) {
            [tiers addObject:[pair objectAtIndex:0]];
        }
    }
    return [[tiers allObjects] sortedArrayUsingSelector:@selector(compare:)];
}
+ (YTFormat *)chooseVideo:(NSArray *)formats maxHeight:(NSInteger)maxHeight {
    YTFormat *best = nil;
    for (YTFormat *format in formats) {
        if (!format.hasVideo || format.hasAudio || ![format isH264]) {
            continue;
        }
        if ([self prefersThirtyFrames] && format.fps > 31) {
            continue;
        }
        NSInteger tier = [format qualityTier];
        if (maxHeight > 0 && tier > maxHeight) {
            continue;
        }
        BOOL better = (best == nil)
            || (tier > [best qualityTier])
            || (tier == [best qualityTier] && format.fps > best.fps);
        if (better) {
            best = format;
        }
    }
    if (best != nil) {
        return best;
    }
    for (YTFormat *format in formats) {
        if (!format.hasVideo || format.hasAudio || ![format isH264]) {
            continue;
        }
        if (best == nil || [format qualityTier] < [best qualityTier]) {
            best = format;
        }
    }
    return best;
}
+ (YTFormat *)chooseAudio:(NSArray *)formats preferredTrack:(NSString *)trackId {
    NSMutableArray *audio = [NSMutableArray array];
    for (YTFormat *format in formats) {
        NSString *mime = [format.mimeType lowercaseString];
        if (!format.hasAudio || format.hasVideo) {
            continue;
        }
        if (mime == nil || [mime rangeOfString:@"mp4a"].location == NSNotFound) {
            continue;
        }
        [audio addObject:format];
    }
    if ([audio count] == 0) {
        return nil;
    }
    YTFormat *best = nil;
    for (YTFormat *format in audio) {
        if ([trackId length] > 0 && ![format.audioTrackId isEqualToString:trackId]) {
            continue;
        }
        if (best == nil || format.bitrate > best.bitrate) {
            best = format;
        }
    }
    if (best != nil) {
        return best;
    }
    for (YTFormat *format in audio) {
        if (!format.audioIsOriginal || format.audioIsCompressed) {
            continue;
        }
        if (best == nil || format.bitrate > best.bitrate) {
            best = format;
        }
    }
    if (best != nil) {
        return best;
    }
    for (YTFormat *format in audio) {
        if (format.audioIsDefault && (best == nil || format.bitrate > best.bitrate)) {
            best = format;
        }
    }
    if (best != nil) {
        return best;
    }
    for (YTFormat *format in audio) {
        if (best == nil || format.bitrate > best.bitrate) {
            best = format;
        }
    }
    return best;
}
+ (BOOL)isBeyondDevice:(NSInteger)height {
    return (height > [self deviceMaxHeight]);
}
+ (NSInteger)deviceMaxHeight {
    static NSInteger maxHeight = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        char model[64] = {0};
        size_t size = sizeof(model);
        sysctlbyname("hw.machine", model, &size, NULL, 0);
        NSString *name = [NSString stringWithUTF8String:model];
        NSLog(@"[YouTube/Потоки] Устройство: %@", name);
        NSString *family = nil;
        NSInteger number = 0;
        NSUInteger at = 0;
        while (at < [name length]) {
            unichar letter = [name characterAtIndex:at];
            if (letter >= '0' && letter <= '9') {
                break;
            }
            at++;
        }
        family = [name substringToIndex:at];
        while (at < [name length]) {
            unichar letter = [name characterAtIndex:at];
            if (letter < '0' || letter > '9') {
                break;
            }
            number = number * 10 + (letter - '0');
            at++;
        }
        BOOL oldChip =
            ([family isEqualToString:@"iPhone"] && number >= 1 && number <= 3) ||
            ([family isEqualToString:@"iPod"]   && number >= 1 && number <= 4) ||
            ([family isEqualToString:@"iPad"]   && number == 1);
        _slowDevice = oldChip;
        maxHeight = oldChip ? 720 : 1080;
        NSLog(@"[YouTube/Потоки] Чип: %@ (%@ %ld), потолок %ldp, "
              @"шестьдесят кадров по умолчанию %@",
              oldChip ? @"A4 или старше" : @"A5 или новее",
              [family length] > 0 ? family : @"?", (long)number,
              (long)maxHeight, oldChip ? @"выключены" : @"включены");
    });
    return maxHeight;
}
+ (void)rememberLadder:(NSArray *)pairs {
    NSMutableDictionary *frames = [NSMutableDictionary dictionary];
    NSMutableSet *all = [NSMutableSet set];
    BOOL thirty = [self prefersThirtyFrames];
    for (NSArray *pair in pairs) {
        NSInteger tier = [[pair objectAtIndex:0] integerValue];
        NSInteger rate = [[pair objectAtIndex:1] integerValue];
        if (tier <= 0) {
            continue;
        }
        NSNumber *key = [NSNumber numberWithInteger:tier];
        [all addObject:key];
        if (thirty && rate > 31) {
            continue;
        }
        NSNumber *have = [frames objectForKey:key];
        if (have == nil || rate > [have integerValue]) {
            [frames setObject:[NSNumber numberWithInteger:rate] forKey:key];
        }
    }
    NSMutableArray *only = [NSMutableArray array];
    for (NSNumber *tier in all) {
        if ([frames objectForKey:tier] == nil) {
            [only addObject:tier];
        }
    }
    @synchronized ([YTStreams class]) {
        _tierFrames = frames;
        _sixtyOnlyTiers = [only sortedArrayUsingSelector:@selector(compare:)];
    }
    NSMutableString *listed = [NSMutableString string];
    for (NSNumber *tier in [[frames allKeys]
             sortedArrayUsingSelector:@selector(compare:)]) {
        [listed appendFormat:@"%@%ldp%ld", [listed length] > 0 ? @", " : @"",
            (long)[tier integerValue],
            (long)[[frames objectForKey:tier] integerValue]];
    }
    for (NSNumber *tier in [self sixtyOnlyHeights]) {
        [listed appendFormat:@"%@%ldp — только 60",
            [listed length] > 0 ? @", " : @"", (long)[tier integerValue]];
    }
    NSLog(@"[YouTube/Потоки] Лестница качеств: %@",
          [listed length] > 0 ? listed : @"пусто");
}
+ (NSInteger)framesForItag:(NSInteger)itag {
    @synchronized ([YTStreams class]) {
        return [[_itagFrames objectForKey:
            [NSNumber numberWithInteger:itag]] integerValue];
    }
}
+ (NSInteger)framesForHeight:(NSInteger)height {
    @synchronized ([YTStreams class]) {
        return [[_tierFrames objectForKey:
            [NSNumber numberWithInteger:height]] integerValue];
    }
}
+ (NSArray *)sixtyOnlyHeights {
    @synchronized ([YTStreams class]) {
        return _sixtyOnlyTiers ?: [NSArray array];
    }
}
+ (BOOL)prefersThirtyFrames {
    [self deviceMaxHeight];
    return ![YTSettings allowsSixtyFrames];
}
+ (BOOL)deviceDislikesSixtyFrames {
    [self deviceMaxHeight];
    return _slowDevice;
}
@end
