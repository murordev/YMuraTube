#import "YTPlayerJs.h"
#import "YTHttp.h"
static NSString *const YTStsKey = @"YTSignatureTimestamp";
static NSString *const YTStsPlayerKey = @"YTSignatureTimestampPlayer";
static NSString *const YTStsUserAgent =
    @"Mozilla/5.0 (SMART-TV; LINUX; Tizen 5.0) AppleWebKit/537.36 (KHTML, like Gecko) "
    @"Version/5.0 TV Safari/537.36";
@implementation YTPlayerJs
static NSInteger YTCachedSts = 0;
static NSString *YTCachedStsPlayer = nil;
static NSString *YTCachedPlayerId = nil;
+ (NSData *)fetch:(NSString *)url range:(NSString *)range {
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestUseProtocolCachePolicy, 30.0);
    if (request == nil) {
        return nil;
    }
    [request setValue:YTStsUserAgent forHTTPHeaderField:@"User-Agent"];
    if ([range length] > 0) {
        [request setValue:range forHTTPHeaderField:@"Range"];
    }
    [request setHTTPShouldHandleCookies:NO];
    YTHttpResponse *response = [YTHttp send:request bodyLimit:0 caching:NO];
    return [response isSuccessful] ? response.body : nil;
}
+ (NSString *)scanPlayerId {
    NSData *page = [self fetch:@"https://www.youtube.com/tv" range:@"bytes=0-262143"];
    NSString *text = [[NSString alloc] initWithData:page encoding:NSISOLatin1StringEncoding];
    if ([text length] == 0) {
        return nil;
    }
    NSRange marker = [text rangeOfString:@"/s/player/"];
    if (marker.location == NSNotFound) {
        return nil;
    }
    NSString *tail = [text substringFromIndex:marker.location];
    NSRange stop = [tail rangeOfString:@".js"];
    if (stop.location == NSNotFound || stop.location > 200) {
        return nil;
    }
    NSString *path = [tail substringToIndex:NSMaxRange(stop)];
    path = [path stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"];
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    return ([parts count] > 3) ? [parts objectAtIndex:3] : nil;
}
+ (NSString *)playerId {
    @synchronized ([YTPlayerJs class]) {
        if ([YTCachedPlayerId length] > 0) {
            return YTCachedPlayerId;
        }
    }
    NSString *found = [self scanPlayerId];
    if ([found length] == 0) {
        return nil;
    }
    @synchronized ([YTPlayerJs class]) {
        YTCachedPlayerId = [found copy];
    }
    return found;
}
+ (void)forgetPlayerId {
    @synchronized ([YTPlayerJs class]) {
        if ([YTCachedPlayerId length] == 0) {
            return;
        }
        NSLog(@"[YouTube/Ключ] Забыли сборку плеера %@ — перечитаем", YTCachedPlayerId);
        YTCachedPlayerId = nil;
    }
}
+ (NSString *)playerScriptUrl {
    NSString *identifier = [self playerId];
    if ([identifier length] == 0) {
        return nil;
    }
    return [NSString stringWithFormat:
        @"https://www.youtube.com/s/player/%@/player_ias.vflset/en_US/base.js",
        identifier];
}
+ (NSInteger)stsIn:(NSData *)data {
    static const char needle[] = "signatureTimestamp";
    const NSUInteger needleLength = sizeof(needle) - 1;
    const char *bytes = (const char *)[data bytes];
    NSUInteger length = [data length];
    if (length <= needleLength) {
        return 0;
    }
    for (NSUInteger i = 0; i + needleLength < length; i++) {
        if (memcmp(bytes + i, needle, needleLength) != 0) {
            continue;
        }
        NSUInteger j = i + needleLength;
        while (j < length && (bytes[j] == ':' || bytes[j] == '=' ||
                              bytes[j] == ' ' || bytes[j] == '"' || bytes[j] == '\'')) {
            j++;
        }
        NSInteger value = 0;
        NSUInteger digits = 0;
        while (j < length && bytes[j] >= '0' && bytes[j] <= '9') {
            value = value * 10 + (bytes[j] - '0');
            digits++;
            j++;
        }
        if (digits > 0) {
            return value;
        }
    }
    return 0;
}
+ (NSInteger)signatureTimestamp {
    NSString *player = [self playerId];
    if ([player length] == 0) {
        NSLog(@"[YouTube/Плеер] Сборка плеера не определилась");
        return 0;
    }
    NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
    @synchronized ([YTPlayerJs class]) {
        if (YTCachedSts > 0 && [YTCachedStsPlayer isEqualToString:player]) {
            return YTCachedSts;
        }
    }
    if ([[settings stringForKey:YTStsPlayerKey] isEqualToString:player]) {
        NSInteger stored = [settings integerForKey:YTStsKey];
        if (stored > 0) {
            @synchronized ([YTPlayerJs class]) {
                YTCachedSts = stored;
                YTCachedStsPlayer = [player copy];
            }
            return stored;
        }
    }
    NSString *script = [self playerScriptUrl];
    if ([script length] == 0) {
        NSLog(@"[YouTube/Плеер] Адрес плеерного скрипта не найден");
        return 0;
    }
    NSData *body = [self fetch:script range:nil];
    if ([body length] == 0) {
        NSLog(@"[YouTube/Плеер] Плеерный скрипт не прочитался");
        return 0;
    }
    NSInteger found = [self stsIn:body];
    if (found <= 0) {
        NSLog(@"[YouTube/Плеер] signatureTimestamp не найден (прочитано %lu КБ)",
              (unsigned long)([body length] / 1024));
        return 0;
    }
    NSLog(@"[YouTube/Плеер] signatureTimestamp = %ld (плеер %@, скрипт %lu КБ)",
          (long)found, player, (unsigned long)([body length] / 1024));
    @synchronized ([YTPlayerJs class]) {
        YTCachedSts = found;
        YTCachedStsPlayer = [player copy];
    }
    [settings setInteger:found forKey:YTStsKey];
    [settings setObject:player forKey:YTStsPlayerKey];
    [settings synchronize];
    return found;
}
@end
