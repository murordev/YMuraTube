#import "YTApi.h"
#import "YTSabr.h"
#import "YTProto.h"
#import "YTStrings.h"
#import "YTAuth.h"
#import "YTHttp.h"
#import "YTJson.h"
#import "YTSettings.h"
#import "YTPlayerJs.h"
#import "YTPoToken.h"
#import "YTWebAuth.h"
#import "YTVideoItem.h"
static NSString *const YTInnertubeKey = @"AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8";
static NSString *const YTTvVersion      = @"7.20250209.19.00";
static NSString *const YTTvPlayerVersion = @"7.20260715.15.00";
static NSString *const YTTvLegacyVersion = @"7.20220918.10.00";
static NSString *YTVersionOverride = nil;
static NSString *const YTWebVersion     = @"2.20260430.08.00";
static NSString *const YTAndroidVersion = @"19.09.37";
static NSString *const YTShortsWebVersion = @"2.20260206.01.00";
static NSString *const YTShortsMwebVersion = @"2.20251222.01.00";
static NSString *const YTShortsAndroidVersion = @"20.10.38";
static NSString *const YTTvUserAgent =
    @"Mozilla/5.0 (SMART-TV; LINUX; Tizen 5.0) AppleWebKit/537.36 (KHTML, like Gecko) "
    @"Version/5.0 TV Safari/537.36";
static NSString *const YTWebUserAgent =
    @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
    @"Chrome/124.0.0.0 Safari/537.36";
static NSString *const YTAndroidVrVersion = @"1.65.10";
static NSString *const YTAndroidVrUserAgent =
    @"com.google.android.apps.youtube.vr.oculus/1.65.10 "
    @"(Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip";
static NSString *const YTVisionVersion = @"1.02";
static NSString *const YTVisionUserAgent =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 "
    @"(KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString *const YTIosVersion = @"20.49.6";
static NSString *const YTIosUserAgent =
    @"com.google.ios.youtube/19.16.3 (iPhone16,2; U; CPU iOS 18_0 like Mac OS X)";
static NSString *const YTVisitorSeedVersion = @"2.20260626.01.00";
static NSString *const YTFallbackVisitorData =
    @"CgtjTS00dGRYTXhBOCif8OnOBjIoCgJQTBIiEh4SHAsMDg8QERITFBUWFxgZGhscHR4fICEiIyQlJicgSA%3D%3D";
static NSString *YTSessionVisitorData = nil;
static NSString *YTSessionDatasyncId = nil;
static NSString *YTStreamUserAgent = nil;
static NSString *YTStreamClient = nil;
static NSString *YTStreamBinding = nil;
static NSString *YTAndroidVrBinding = nil;
static NSString *YTStreamVideoId = nil;
static const NSTimeInterval YTFeedTTL = 120;
@implementation YTApi
#pragma mark Язык
static NSInteger YTLocaleRelax = 0;
static BOOL YTUseDatasyncMark = NO;
+ (BOOL)switchIdentityForm {
    @synchronized ([YTApi class]) {
        if (YTUseDatasyncMark) {
            return NO;
        }
        if ([[self activeAccountPage] length] == 0 ||
            [[self activeAccountDatasync] length] == 0) {
            return NO;
        }
        YTUseDatasyncMark = YES;
    }
    NSLog(@"[YouTube/Аккаунт] `pageId` сервер не принял — переходим "
          @"на пару «профиль||владелец»");
    [YTHttp dropMemoryCache];
    return YES;
}
+ (NSString *)behalfMark {
    @synchronized ([YTApi class]) {
        if (YTUseDatasyncMark) {
            NSString *pair = [self activeAccountDatasync];
            if ([pair length] > 0) {
                return pair;
            }
        }
    }
    return [self activeAccountPage];
}
+ (BOOL)relaxLocale {
    NSString *wasHl = [self hl];
    NSString *wasGl = [self gl];
    @synchronized ([YTApi class]) {
        if (YTLocaleRelax >= 2) {
            return NO;
        }
        YTLocaleRelax++;
    }
    NSLog(@"[YouTube/API] Уступаем локаль (ступень %ld): было hl=%@ gl=%@, "
          @"стало hl=%@ gl=%@",
          (long)YTLocaleRelax, wasHl, wasGl, [self hl], [self gl]);
    return YES;
}
+ (NSString *)hl {
    @synchronized ([YTApi class]) {
        if (YTLocaleRelax >= 2) {
            return @"en";
        }
    }
    NSString *chosen = [YTSettings language];
    if ([chosen length] > 0) {
        return chosen;
    }
    NSArray *languages = [[NSUserDefaults standardUserDefaults] objectForKey:@"AppleLanguages"];
    NSString *first = [languages count] > 0 ? [languages objectAtIndex:0] : @"en";
    NSRange dash = [first rangeOfString:@"-"];
    return dash.location != NSNotFound ? [first substringToIndex:dash.location] : first;
}
+ (NSString *)gl {
    @synchronized ([YTApi class]) {
        if (YTLocaleRelax >= 1) {
            return @"US";
        }
    }
    NSLocale *locale = [NSLocale currentLocale];
    NSString *country = [locale objectForKey:NSLocaleCountryCode];
    return [country length] == 2 ? country : @"US";
}
#pragma mark Контексты клиентов
+ (NSDictionary *)clientContext:(NSString *)client {
    NSMutableDictionary *context = [NSMutableDictionary dictionary];
    [context setObject:client forKey:@"clientName"];
    [context setObject:[self hl] forKey:@"hl"];
    [context setObject:[self gl] forKey:@"gl"];
    if ([client isEqualToString:@"TVHTML5"]) {
        [context setObject:YTVersionOverride ?: YTTvVersion forKey:@"clientVersion"];
        [context setObject:@"TV" forKey:@"platform"];
        [context setObject:@"Samsung" forKey:@"deviceMake"];
        [context setObject:@"SmartTV" forKey:@"deviceModel"];
        [context setObject:@"Tizen" forKey:@"osName"];
        [context setObject:@"5.0" forKey:@"osVersion"];
    } else if ([client isEqualToString:@"MWEB"]) {
        [context setObject:YTShortsMwebVersion forKey:@"clientVersion"];
        [context setObject:@"MOBILE" forKey:@"platform"];
    } else if ([client isEqualToString:@"ANDROID"]) {
        [context setObject:YTAndroidVersion forKey:@"clientVersion"];
        [context setObject:@"MOBILE" forKey:@"platform"];
        [context setObject:@"Android" forKey:@"osName"];
        [context setObject:@"11" forKey:@"osVersion"];
        [context setObject:[NSNumber numberWithInt:30] forKey:@"androidSdkVersion"];
        [context setObject:@"Google" forKey:@"deviceMake"];
        [context setObject:@"Pixel 5" forKey:@"deviceModel"];
    } else {
        [context setObject:YTWebVersion forKey:@"clientVersion"];
    }
    return context;
}
+ (NSString *)clientNumber:(NSString *)client {
    if ([client isEqualToString:@"TVHTML5"]) { return @"85"; }
    if ([client isEqualToString:@"ANDROID"]) { return @"3"; }
    if ([client isEqualToString:@"MWEB"])    { return @"2"; }
    return @"1";
}
+ (NSString *)clientVersion:(NSString *)client {
    if ([YTVersionOverride length] > 0) {
        return YTVersionOverride;
    }
    if ([client isEqualToString:@"TVHTML5"]) { return YTTvVersion; }
    if ([client isEqualToString:@"ANDROID"]) { return YTAndroidVersion; }
    if ([client isEqualToString:@"MWEB"])    { return YTShortsMwebVersion; }
    return YTWebVersion;
}
+ (NSString *)userAgent:(NSString *)client {
    if ([client isEqualToString:@"TVHTML5"]) { return YTTvUserAgent; }
    if ([client isEqualToString:@"ANDROID"]) {
        return [NSString stringWithFormat:
            @"com.google.android.youtube/%@ (Linux; U; Android 11) gzip", YTAndroidVersion];
    }
    return YTWebUserAgent;
}
#pragma mark Запрос
+ (NSDictionary *)post:(NSString *)endpoint
                      body:(NSDictionary *)body
                    client:(NSString *)client
                 authorize:(BOOL)authorize
                       ttl:(NSTimeInterval)ttl {
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:body];
    NSMutableDictionary *context = [NSMutableDictionary dictionaryWithObject:
        [self clientContext:client] forKey:@"client"];
    BOOL toldWho = ![client isEqualToString:@"TVHTML5"]
                && ![client isEqualToString:@"ANDROID"]
                 ? (!authorize && [YTWebAuth isSignedIn])
                 : NO;
    if (authorize && [[YTAuth accessToken] length] > 0) {
        toldWho = YES;
    }
    NSString *behalf = toldWho ? [self behalfMark] : nil;
    if ([behalf length] > 0) {
        [context setObject:[NSDictionary dictionaryWithObject:behalf
                                                       forKey:@"onBehalfOfUser"]
                    forKey:@"user"];
    }
    [payload setObject:context forKey:@"context"];
    NSString *url = [NSString stringWithFormat:
        @"https://www.youtube.com/youtubei/v1/%@?key=%@&prettyPrint=false",
        endpoint, YTInnertubeKey];
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestUseProtocolCachePolicy, 25.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPMethod:@"POST"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:[self userAgent:client] forHTTPHeaderField:@"User-Agent"];
    [request setValue:[self clientNumber:client] forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [request setValue:[self clientVersion:client] forHTTPHeaderField:@"X-YouTube-Client-Version"];
    [request setValue:[NSString stringWithFormat:@"%@,%@;q=0.9", [self hl], [self hl]]
   forHTTPHeaderField:@"Accept-Language"];
    if (authorize) {
        NSString *token = [YTAuth accessToken];
        if ([token length] > 0) {
            [request setValue:[@"Bearer " stringByAppendingString:token]
           forHTTPHeaderField:@"Authorization"];
        }
    }
    BOOL webClient = ![client isEqualToString:@"TVHTML5"]
        && ![client isEqualToString:@"ANDROID"];
    BOOL signedWithSession = NO;
    if (webClient && !authorize && [YTWebAuth isSignedIn]) {
        NSString *origin = @"https://www.youtube.com";
        NSString *signature = [YTWebAuth authorizationForOrigin:origin];
        if (signature != nil) {
            [request setValue:signature forHTTPHeaderField:@"Authorization"];
            [request setValue:@"0" forHTTPHeaderField:@"X-Goog-AuthUser"];
            [request setValue:origin forHTTPHeaderField:@"Origin"];
            [request setValue:origin forHTTPHeaderField:@"X-Origin"];
            signedWithSession = YES;
        }
    }
    [request setHTTPShouldHandleCookies:signedWithSession];
    [request setHTTPBody:[YTJson encode:payload]];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSLog(@"[YouTube/API] Локаль запросов: hl=%@, gl=%@", [self hl], [self gl]);
    });
    NSString *how = @"";
    if (webClient && !authorize && [YTWebAuth isSignedIn]) {
        how = @", веб-сессия";
    } else if (authorize && [[YTAuth accessToken] length] > 0) {
        how = @", токен";
    }
    NSString *what = @"";
    if ([endpoint isEqualToString:@"browse"]) {
        NSString *browseId = [YTJson textIn:payload key:@"browseId"];
        if ([browseId length] == 0 && [payload objectForKey:@"continuation"] != nil) {
            browseId = @"продолжение";
        }
        if ([browseId length] > 0) {
            what = [NSString stringWithFormat:@" %@", browseId];
        }
    }
    NSLog(@"[YouTube/API] → %@%@ (%@%@)", endpoint, what, client, how);
    YTHttpResponse *response = ttl > 0
        ? [YTHttp send:request bodyLimit:12 * 1024 * 1024 cacheForTTL:ttl]
        : [YTHttp send:request bodyLimit:12 * 1024 * 1024];
    if (![response isSuccessful]) {
        NSError *error = response.error;
        NSLog(@"[YouTube/API] %@ (%@): код %ld, %@ %ld — %@", endpoint, client,
              (long)response.statusCode,
              [error domain] ?: @"без ошибки", (long)[error code],
              [error localizedDescription] ?: @"");
        NSString *said = [[NSString alloc] initWithData:response.body
                                               encoding:NSUTF8StringEncoding];
        if ([said length] > 0) {
            NSLog(@"[YouTube/API] %@ ответил: %@", endpoint,
                  [said length] > 500 ? [said substringToIndex:500] : said);
        }
        if (response.statusCode == 400 && [self relaxLocale]) {
            NSLog(@"[YouTube/API] Повторяем %@ (%@)", endpoint, client);
            return [self post:endpoint body:body client:client
                    authorize:authorize ttl:ttl];
        }
        if (response.statusCode == 401 && [behalf length] > 0 &&
            [self switchIdentityForm]) {
            NSLog(@"[YouTube/API] Повторяем %@ (%@) с другой приметой канала",
                  endpoint, client);
            return [self post:endpoint body:body client:client
                    authorize:authorize ttl:ttl];
        }
        return nil;
    }
    NSLog(@"[YouTube/API] ← %@ (%@): %lu КБ", endpoint, client,
          (unsigned long)([response.body length] / 1024));
    return [YTJson parse:response.body];
}
#pragma mark Продолжение
+ (NSString *)continuationIn:(id)tree {
    NSDictionary *item = [YTJson findFirst:@"continuationItemRenderer"
                                        in:tree limit:200000];
    if (item != nil) {
        NSDictionary *endpoint = [YTJson objectIn:item key:@"continuationEndpoint"];
        NSDictionary *command = [YTJson objectIn:endpoint key:@"continuationCommand"];
        NSString *token = [YTJson textIn:command key:@"token"];
        if (token != nil) {
            return token;
        }
    }
    NSDictionary *next = [YTJson findFirst:@"nextContinuationData" in:tree limit:200000];
    NSString *token = [YTJson textIn:next key:@"continuation"];
    if ([token length] > 0) {
        return token;
    }
    NSDictionary *reload = [YTJson findFirst:@"reloadContinuationData"
                                          in:tree limit:200000];
    return [YTJson textIn:reload key:@"continuation"];
}
static void YTCollectRendererNames(id node, NSMutableDictionary *counts, NSInteger depth) {
    if (depth > 40 || counts == nil) {
        return;
    }
    if ([node isKindOfClass:[NSDictionary class]]) {
        for (NSString *key in node) {
            if ([key hasSuffix:@"Renderer"] || [key hasSuffix:@"ViewModel"]) {
                NSNumber *seen = [counts objectForKey:key];
                [counts setObject:[NSNumber numberWithInteger:[seen integerValue] + 1]
                           forKey:key];
            }
            YTCollectRendererNames([node objectForKey:key], counts, depth + 1);
        }
        return;
    }
    if ([node isKindOfClass:[NSArray class]]) {
        for (id item in node) {
            YTCollectRendererNames(item, counts, depth + 1);
        }
    }
}
+ (NSDictionary *)feedFrom:(NSDictionary *)json {
    if (json == nil) {
        return nil;
    }
    NSArray *items = [YTVideoItem parseFrom:json];
    if ([items count] == 0) {
        NSMutableString *note = [NSMutableString string];
        for (NSString *key in [json allKeys]) {
            [note appendFormat:@"%@%@", [note length] > 0 ? @", " : @"", key];
        }
        NSDictionary *error = [YTJson objectIn:json key:@"error"];
        if (error != nil) {
            [note appendFormat:@"; ошибка %ld %@ (%@)",
                (long)[YTJson intIn:error key:@"code"],
                [YTJson stringIn:error key:@"status" fallback:@"?"],
                [YTJson stringIn:error key:@"message" fallback:@"?"]];
        }
        for (NSDictionary *alert in [YTJson findAll:@"alertRenderer" in:json limit:2000]) {
            NSString *text = [YTJson renderedText:alert key:@"text"];
            if ([text length] > 0) {
                [note appendFormat:@"; окно: %@", text];
            }
        }
        NSLog(@"[YouTube/API] Ответ разобран, но роликов в нём нет — поля: %@", note);
        if ([YTJson objectIn:json key:@"contents"] != nil) {
            NSMutableDictionary *counts = [NSMutableDictionary dictionary];
            YTCollectRendererNames(json, counts, 0);
            NSArray *names = [[counts allKeys] sortedArrayUsingComparator:
                ^NSComparisonResult(NSString *first, NSString *second) {
                    return [[counts objectForKey:second] compare:[counts objectForKey:first]];
                }];
            NSMutableString *shelves = [NSMutableString string];
            for (NSUInteger i = 0; i < [names count] && i < 12; i++) {
                NSString *name = [names objectAtIndex:i];
                [shelves appendFormat:@"%@%@×%@", [shelves length] > 0 ? @", " : @"",
                    name, [counts objectForKey:name]];
            }
            NSLog(@"[YouTube/API] Что в ответе лежит: %@", shelves);
        }
    }
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    [result setObject:items forKey:@"items"];
    NSString *continuation = [self continuationIn:json];
    if (continuation != nil) {
        [result setObject:continuation forKey:@"continuation"];
    }
    return result;
}
#pragma mark Лента
+ (NSDictionary *)homeFeed:(NSString *)continuation {
    return [self homeFeedWithParams:nil continuation:continuation];
}
+ (NSDictionary *)homeFeedWithParams:(NSString *)params continuation:(NSString *)continuation {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:@"FEwhat_to_watch" forKey:@"browseId"];
        if ([params length] > 0) {
            [body setObject:params forKey:@"params"];
        }
    }
    return [self feedFrom:[self post:@"browse"
                                body:body
                              client:@"TVHTML5"
                           authorize:YES
                                 ttl:[continuation length] > 0 ? 0 : YTFeedTTL]];
}
+ (NSString *)listTokenIn:(NSDictionary *)node {
    NSDictionary *first = [YTJson objectAt:[YTJson arrayIn:node key:@"continuations"]
                                     index:0];
    NSString *token = [YTJson textIn:[YTJson objectIn:first key:@"nextContinuationData"]
                                 key:@"continuation"];
    if ([token length] > 0) {
        return token;
    }
    return [YTJson textIn:[YTJson objectIn:first key:@"reloadContinuationData"]
                      key:@"continuation"];
}
+ (NSString *)liveContinuationIn:(NSDictionary *)json {
    NSDictionary *contents = [YTJson objectIn:json key:@"continuationContents"];
    NSDictionary *horizontal = [YTJson objectIn:contents
                                            key:@"horizontalListContinuation"];
    if (horizontal != nil) {
        return [self listTokenIn:horizontal];
    }
    NSDictionary *section = [YTJson objectIn:contents key:@"sectionListContinuation"];
    if (section == nil) {
        section = [YTJson findFirst:@"sectionListRenderer" in:json limit:200000];
    }
    NSString *token = [self listTokenIn:section];
    if ([token length] > 0) {
        return token;
    }
    return [self continuationIn:json];
}
+ (NSArray *)shelvesIn:(NSDictionary *)json {
    NSMutableArray *groups = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *names = [NSArray arrayWithObjects:
        @"shelfRenderer", @"richShelfRenderer", @"itemSectionRenderer", nil];
    for (NSDictionary *hit in [YTJson findAllOfAny:names in:json limit:200000]) {
        NSDictionary *node = [hit objectForKey:@"node"];
        NSString *title = [self historyDayTitleIn:node];
        if ([title length] == 0) {
            NSDictionary *lockup = [YTJson findFirst:@"avatarLockupRenderer"
                                                  in:[YTJson objectIn:node
                                                                  key:@"headerRenderer"]
                                               limit:400];
            title = [YTJson renderedText:lockup key:@"title"];
        }
        if ([title length] == 0) {
            continue;
        }
        NSMutableArray *items = [NSMutableArray array];
        for (YTVideoItem *item in [YTVideoItem parseFrom:node]) {
            NSString *key = [item.videoId length] > 0 ? item.videoId : item.title;
            if ([key length] == 0 || [seen containsObject:key]) {
                continue;
            }
            [seen addObject:key];
            [items addObject:item];
        }
        if ([items count] == 0) {
            continue;
        }
        NSString *more = [self listTokenIn:
            [YTJson objectIn:[YTJson objectIn:node key:@"content"]
                         key:@"horizontalListRenderer"]];
        NSMutableDictionary *group = [NSMutableDictionary dictionary];
        [group setObject:title forKey:@"title"];
        [group setObject:items forKey:@"items"];
        if ([more length] > 0) {
            [group setObject:more forKey:@"more"];
        }
        [groups addObject:group];
    }
    return groups;
}
+ (NSDictionary *)liveFeed:(NSString *)continuation {
    BOOL signedIn = [YTAuth isSignedIn];
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:(signedIn ? @"FEtopics_live" : @"UC4R8DWoMoI7CAwX8_LjQHig")
                 forKey:@"browseId"];
    }
    NSDictionary *json = [self post:@"browse"
                               body:body
                             client:(signedIn ? @"TVHTML5" : @"WEB")
                          authorize:signedIn
                                ttl:0];
    if (json == nil) {
        return nil;
    }
    NSMutableDictionary *result =
        [NSMutableDictionary dictionaryWithDictionary:[self feedFrom:json]];
    NSString *token = [self liveContinuationIn:json];
    if ([token length] > 0) {
        [result setObject:token forKey:@"continuation"];
    } else {
        [result removeObjectForKey:@"continuation"];
    }
    NSArray *groups = [self shelvesIn:json];
    if ([groups count] > 0) {
        [result setObject:groups forKey:@"groups"];
    } else if ([continuation length] == 0) {
        NSMutableDictionary *counts = [NSMutableDictionary dictionary];
        YTCollectRendererNames(json, counts, 0);
        NSArray *names = [[counts allKeys] sortedArrayUsingComparator:
            ^NSComparisonResult(NSString *first, NSString *second) {
                return [[counts objectForKey:second] compare:[counts objectForKey:first]];
            }];
        NSMutableString *listed = [NSMutableString string];
        for (NSUInteger i = 0; i < [names count] && i < 14; i++) {
            NSString *name = [names objectAtIndex:i];
            [listed appendFormat:@"%@%@×%@", [listed length] > 0 ? @", " : @"",
                name, [counts objectForKey:name]];
        }
        NSLog(@"[YouTube/API] Эфиры: полок нет, в ответе лежит: %@", listed);
    }
    NSLog(@"[YouTube/API] Эфиры (%@): полок %lu, роликов %lu, продолжение %@",
          signedIn ? @"раздел TV" : @"канал, без входа",
          (unsigned long)[groups count],
          (unsigned long)[[result objectForKey:@"items"] count],
          [result objectForKey:@"continuation"] != nil ? @"есть" : @"нет");
    return result;
}
+ (NSArray *)homeCategories {
    static NSArray *categories = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *flat = [NSArray arrayWithObjects:
            YTLoc(@"Все"), @"",
            YTLoc(@"Фильмы и анимация"), @"Film & Animation",
            YTLoc(@"Авто"), @"Autos & Vehicles",
            YTLoc(@"Музыка"), @"Music",
            YTLoc(@"Животные"), @"Pets & Animals",
            YTLoc(@"Спорт"), @"Sports",
            YTLoc(@"Короткометражки"), @"Short Movies",
            YTLoc(@"Путешествия"), @"Travel & Events",
            YTLoc(@"Игры"), @"Gaming",
            YTLoc(@"Влоги"), @"Videoblogging",
            YTLoc(@"Люди и блоги"), @"People & Blogs",
            YTLoc(@"Юмор"), @"Comedy videos",
            YTLoc(@"Развлечения"), @"Entertainment",
            YTLoc(@"Новости и политика"), @"News & Politics",
            YTLoc(@"Стиль"), @"Howto & Style",
            YTLoc(@"Образование"), @"Education",
            YTLoc(@"Наука и техника"), @"Science & Technology",
            YTLoc(@"Благотворительность"), @"Nonprofits & Activism",
            YTLoc(@"Кино"), @"Movies",
            YTLoc(@"Аниме"), @"Anime Animation",
            YTLoc(@"Боевики"), @"Action Adventure movies",
            YTLoc(@"Классика"), @"Classic movies",
            YTLoc(@"Комедии"), @"Comedy movies",
            YTLoc(@"Документальные"), @"Documentary movies",
            YTLoc(@"Драмы"), @"Drama movies",
            YTLoc(@"Семейные"), @"Family movies",
            YTLoc(@"Зарубежные"), @"Foreign movies",
            YTLoc(@"Ужасы"), @"Horror movies",
            YTLoc(@"Фантастика"), @"Sci-Fi Fantasy movies",
            YTLoc(@"Триллеры"), @"Thriller movies",
            @"Shorts", @"YouTube Shorts",
            YTLoc(@"Сериалы"), @"Shows",
            YTLoc(@"Трейлеры"), @"Trailers",
            nil];
        NSMutableArray *list = [NSMutableArray array];
        for (NSUInteger i = 0; i + 1 < [flat count]; i += 2) {
            NSMutableDictionary *entry = [NSMutableDictionary dictionary];
            [entry setObject:[flat objectAtIndex:i] forKey:@"title"];
            NSString *query = [flat objectAtIndex:i + 1];
            if ([query length] > 0) {
                [entry setObject:query forKey:@"query"];
            }
            [list addObject:entry];
        }
        NSMutableDictionary *live = [NSMutableDictionary dictionary];
        [live setObject:YTLoc(@"Сейчас в эфире") forKey:@"title"];
        [live setObject:@"FEtopics_live" forKey:@"browse"];
        [list insertObject:live atIndex:1];
        categories = [list copy];
    });
    return categories;
}
#pragma mark Поиск
+ (NSDictionary *)search:(NSString *)query continuation:(NSString *)continuation {
    return [self search:query continuation:continuation kind:YTSearchVideos];
}
+ (NSDictionary *)search:(NSString *)query
            continuation:(NSString *)continuation
                    kind:(YTSearchKind)kind {
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:query forKey:@"query"];
        NSString *params = nil;
        switch (kind) {
            case YTSearchPlaylists: params = @"EgIQAw=="; break;
            case YTSearchChannels:  params = @"EgIQAg=="; break;
            case YTSearchShorts:    params = nil;        break;
            default:                params = @"EgIQAQ=="; break;
        }
        if (params != nil) {
            [body setObject:params forKey:@"params"];
        }
    }
    BOOL asTv = [YTAuth isSignedIn] && ![YTWebAuth isSignedIn];
    NSDictionary *json = [self post:@"search"
                               body:body
                             client:asTv ? @"TVHTML5" : @"WEB"
                          authorize:asTv
                                ttl:0];
    while (json != nil &&
           [YTJson objectIn:json key:@"contents"] == nil &&
           [continuation length] == 0 &&
           [self relaxLocale]) {
        NSLog(@"[YouTube/API] Поиск ничего не дал — повторяем");
        json = [self post:@"search" body:body
                    client:asTv ? @"TVHTML5" : @"WEB" authorize:asTv ttl:0];
    }
    if (kind == YTSearchChannels) {
        NSMutableDictionary *feed = [NSMutableDictionary dictionaryWithDictionary:
            [self feedFrom:json]];
        [feed setObject:[YTVideoItem parseChannelsFrom:json] forKey:@"items"];
        return feed;
    }
    if (kind != YTSearchShorts) {
        NSMutableDictionary *feed = [NSMutableDictionary dictionaryWithDictionary:
            [self feedFrom:json] ?: [NSDictionary dictionary]];
        if ([[feed objectForKey:@"items"] count] == 0 && json != nil &&
            ![YTSettings hidesShorts]) {
            NSArray *shorts = [YTVideoItem parseShortsFrom:json];
            if ([shorts count] > 0) {
                NSLog(@"[YouTube/API] Обычных роликов в выдаче нет, "
                      @"зато вертикальных %lu — показываем их",
                      (unsigned long)[shorts count]);
                [feed setObject:shorts forKey:@"items"];
            }
        }
        return feed;
    }
    NSMutableDictionary *feed = [NSMutableDictionary dictionaryWithDictionary:
        [self feedFrom:json]];
    [feed setObject:[YTVideoItem parseShortsFrom:json] forKey:@"items"];
    return feed;
}
+ (NSArray *)searchSuggestions:(NSString *)query {
    if ([query length] == 0) {
        return nil;
    }
    NSString *url = [NSString stringWithFormat:
        @"https://suggestqueries.google.com/complete/search?client=youtube&ds=yt&hl=%@&q=%@",
        [self hl], YTEncodeParameter(query)];
    NSMutableURLRequest *request = YTRequest(url, NSURLRequestUseProtocolCachePolicy, 10.0);
    if (request == nil) {
        return nil;
    }
    YTHttpResponse *response = [YTHttp send:request bodyLimit:256 * 1024];
    if (![response isSuccessful]) {
        return nil;
    }
    NSString *text = [response text];
    NSRange open = [text rangeOfString:@"("];
    NSRange close = [text rangeOfString:@")" options:NSBackwardsSearch];
    if (open.location == NSNotFound || close.location == NSNotFound ||
        close.location <= open.location) {
        return nil;
    }
    NSRange inner = NSMakeRange(open.location + 1, close.location - open.location - 1);
    NSData *payload = [[text substringWithRange:inner] dataUsingEncoding:NSUTF8StringEncoding];
    id parsed = [NSJSONSerialization JSONObjectWithData:payload options:0 error:NULL];
    if (![parsed isKindOfClass:[NSArray class]] || [parsed count] < 2) {
        return nil;
    }
    id list = [parsed objectAtIndex:1];
    if (![list isKindOfClass:[NSArray class]]) {
        return nil;
    }
    NSMutableArray *suggestions = [NSMutableArray array];
    for (id row in list) {
        if ([row isKindOfClass:[NSArray class]] && [row count] > 0) {
            id first = [row objectAtIndex:0];
            if ([first isKindOfClass:[NSString class]]) {
                [suggestions addObject:first];
            }
        } else if ([row isKindOfClass:[NSString class]]) {
            [suggestions addObject:row];
        }
    }
    return suggestions;
}
#pragma mark Ролик
+ (NSDictionary *)videoDetails:(NSString *)videoId {
    return [self videoDetails:videoId playlist:nil];
}
+ (NSDictionary *)videoDetails:(NSString *)videoId playlist:(NSString *)playlistId {
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:videoId forKey:@"videoId"];
    if ([playlistId length] > 0) {
        [body setObject:playlistId forKey:@"playlistId"];
    }
    NSDictionary *json = [self postNext:body];
    if (json == nil) {
        return nil;
    }
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSString *chatToken = [self liveChatTokenIn:json];
    if ([chatToken length] > 0) {
        [result setObject:chatToken forKey:@"liveChatToken"];
    }
    NSDictionary *primary = [YTJson findFirst:@"videoPrimaryInfoRenderer" in:json limit:6000];
    NSDictionary *secondary = [YTJson findFirst:@"videoSecondaryInfoRenderer" in:json limit:6000];
    NSString *title = [YTJson renderedText:primary key:@"title"];
    [result setObject:(title ?: @"") forKey:@"title"];
    NSString *views = [YTJson renderedText:
        [YTJson objectIn:[YTJson objectIn:primary key:@"viewCount"] key:@"videoViewCountRenderer"]
        key:@"viewCount"];
    if (views != nil) { [result setObject:views forKey:@"views"]; }
    NSString *published = [YTJson renderedText:primary key:@"dateText"];
    if (published != nil) { [result setObject:published forKey:@"published"]; }
    NSDictionary *owner = [YTJson findFirst:@"videoOwnerRenderer" in:secondary limit:2000];
    NSString *channelTitle = [YTJson renderedText:owner key:@"title"];
    if (channelTitle != nil) { [result setObject:channelTitle forKey:@"channelTitle"]; }
    NSString *subscribers = [YTJson renderedText:owner key:@"subscriberCountText"];
    if (subscribers != nil) { [result setObject:subscribers forKey:@"subscribers"]; }
    NSString *avatar = [YTJson thumbnailIn:owner key:@"thumbnail" minWidth:88];
    if (avatar != nil) { [result setObject:avatar forKey:@"channelThumbnail"]; }
    NSDictionary *browse = [YTJson findFirst:@"browseEndpoint" in:owner limit:500];
    NSString *channelId = [YTJson textIn:browse key:@"browseId"];
    if (channelId != nil) { [result setObject:channelId forKey:@"channelId"]; }
    NSString *description = [YTJson renderedText:secondary key:@"attributedDescription"];
    if (description == nil) {
        description = [YTJson renderedText:secondary key:@"description"];
    }
    if (description == nil) {
        NSDictionary *attributed = [YTJson objectIn:secondary key:@"attributedDescription"];
        description = [YTJson textIn:attributed key:@"content"];
    }
    if (description != nil) { [result setObject:description forKey:@"description"]; }
    NSDictionary *likeButton = [YTJson findFirst:@"segmentedLikeDislikeButtonViewModel"
                                              in:json limit:6000];
    NSDictionary *likeBranch = [YTJson findFirst:@"likeButtonViewModel"
                                              in:likeButton limit:1000];
    NSDictionary *likeToggle = [YTJson findFirst:@"toggleButtonViewModel"
                                              in:(likeBranch ?: likeButton) limit:1000];
    NSDictionary *likeDefault = [YTJson objectIn:likeToggle key:@"defaultButtonViewModel"];
    NSDictionary *likeInner = [YTJson findFirst:@"buttonViewModel"
                                             in:(likeDefault ?: likeToggle) limit:500];
    NSString *likes = [YTJson textIn:likeInner key:@"title"];
    if (likes == nil) {
        NSDictionary *old = [YTJson findFirst:@"toggleButtonRenderer" in:json limit:6000];
        likes = [YTJson renderedText:old key:@"defaultText"];
    }
    if (likes != nil) { [result setObject:likes forKey:@"likes"]; }
    NSDictionary *secondaryResults = [YTJson findFirst:@"secondaryResults" in:json limit:6000];
    [result setObject:[YTVideoItem parseFrom:secondaryResults] forKey:@"related"];
    NSDictionary *queue = [YTJson objectIn:[YTJson findFirst:@"playlist" in:json limit:6000]
                                       key:@"playlist"];
    if (queue != nil) {
        NSArray *items = [YTVideoItem parseFrom:[YTJson arrayIn:queue key:@"contents"]];
        if ([items count] > 0) {
            [result setObject:items forKey:@"queue"];
            NSString *queueTitle = [YTJson textIn:queue key:@"title"];
            if (queueTitle == nil) {
                queueTitle = [YTJson renderedText:queue key:@"titleText"];
            }
            if (queueTitle != nil) {
                [result setObject:queueTitle forKey:@"queueTitle"];
            }
            [result setObject:[NSNumber numberWithInteger:
                [YTJson intIn:queue key:@"currentIndex"]] forKey:@"queueIndex"];
        }
    }
    NSArray *panels = [YTJson findAll:@"engagementPanelSectionListRenderer" in:json limit:6000];
    for (NSDictionary *panel in panels) {
        NSString *identifier = [YTJson textIn:panel key:@"panelIdentifier"];
        if (![identifier isEqualToString:@"engagement-panel-comments-section"] &&
            ![identifier isEqualToString:@"comment-item-section"]) {
            continue;
        }
        NSString *token = [self continuationIn:panel];
        if (token != nil) {
            [result setObject:token forKey:@"commentsToken"];
        }
        if ([result objectForKey:@"comments"] == nil) {
            NSDictionary *header = [YTJson findFirst:@"engagementPanelTitleHeaderRenderer"
                                                  in:panel limit:600];
            NSString *count = [YTJson renderedText:header key:@"contextualInfo"];
            if ([count length] > 0) {
                [result setObject:count forKey:@"comments"];
            }
        }
        break;
    }
    NSDictionary *state = [self watchState:videoId];
    for (NSString *key in state) {
        [result setObject:[state objectForKey:key] forKey:key];
    }
    return result;
}
+ (void)collectCommentMarks:(NSDictionary *)node into:(NSMutableDictionary *)entry {
    NSString *reply = [YTJson findString:@"createReplyParams" in:node limit:20000];
    if ([reply length] > 0) {
        [entry setObject:reply forKey:@"reply"];
    }
    NSString *edit = [YTJson findString:@"updateCommentParams" in:node limit:20000];
    if ([edit length] == 0) {
        edit = [YTJson findString:@"updateReplyParams" in:node limit:20000];
    }
    if ([edit length] > 0) {
        [entry setObject:edit forKey:@"edit"];
    }
}
+ (NSString *)listContinuationIn:(id)tree {
    NSMutableArray *actions = [NSMutableArray array];
    [actions addObjectsFromArray:[YTJson findAll:@"appendContinuationItemsAction"
                                              in:tree limit:200000]];
    [actions addObjectsFromArray:[YTJson findAll:@"reloadContinuationItemsCommand"
                                              in:tree limit:200000]];
    for (NSDictionary *action in actions) {
        NSArray *items = [YTJson arrayIn:action key:@"continuationItems"];
        if ([items count] == 0) {
            continue;
        }
        NSDictionary *tail = [YTJson objectAt:items index:[items count] - 1];
        NSDictionary *renderer = [YTJson objectIn:tail key:@"continuationItemRenderer"];
        if (renderer == nil) {
            continue;
        }
        NSDictionary *endpoint = [YTJson objectIn:renderer key:@"continuationEndpoint"];
        NSDictionary *command = [YTJson objectIn:endpoint key:@"continuationCommand"];
        NSString *token = [YTJson textIn:command key:@"token"];
        if ([token length] > 0) {
            return token;
        }
    }
    return nil;
}
+ (NSString *)repliesContinuationIn:(id)tree {
    NSArray *items = [YTJson findAll:@"continuationItemRenderer" in:tree limit:200000];
    for (NSDictionary *item in items) {
        NSDictionary *button = [YTJson objectIn:[YTJson objectIn:item key:@"button"]
                                            key:@"buttonRenderer"];
        NSDictionary *command =
            [YTJson objectIn:[YTJson objectIn:button key:@"command"]
                         key:@"continuationCommand"];
        NSString *token = [YTJson textIn:command key:@"token"];
        if ([token length] > 0) {
            return token;
        }
    }
    return nil;
}
+ (NSString *)legacyContinuationIn:(id)tree {
    NSDictionary *next = [YTJson findFirst:@"nextContinuationData" in:tree limit:200000];
    NSString *token = [YTJson textIn:next key:@"continuation"];
    if ([token length] > 0) {
        return token;
    }
    NSDictionary *reload = [YTJson findFirst:@"reloadContinuationData"
                                          in:tree limit:200000];
    return [YTJson textIn:reload key:@"continuation"];
}
+ (NSDictionary *)comments:(NSString *)token {
    return [self comments:token replies:NO];
}
+ (NSDictionary *)comments:(NSString *)token replies:(BOOL)replies {
    if ([token length] == 0) {
        return nil;
    }
    NSDictionary *json = [self postNext:
        [NSDictionary dictionaryWithObject:token forKey:@"continuation"]];
    if (json == nil) {
        return nil;
    }
    NSMutableArray *comments = [NSMutableArray array];
    NSArray *payloads = [YTJson findAll:@"commentEntityPayload" in:json limit:200000];
    NSMutableArray *threads = [NSMutableArray array];
    for (NSDictionary *thread in
         [YTJson findAll:@"commentThreadRenderer" in:json limit:200000]) {
        NSString *token = [self continuationIn:[YTJson objectIn:thread key:@"replies"]];
        if ([token length] == 0) {
            continue;
        }
        NSString *key = nil;
        for (NSDictionary *view in [YTJson findAll:@"commentViewModel"
                                                in:thread limit:600]) {
            key = [YTJson textIn:view key:@"toolbarStateKey"];
            if ([key length] > 0) {
                break;
            }
        }
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        [entry setObject:token forKey:@"token"];
        if ([key length] > 0) { [entry setObject:key forKey:@"key"]; }
        [self collectCommentMarks:thread into:entry];
        [threads addObject:entry];
    }
    NSMutableArray *marks = [NSMutableArray array];
    for (NSDictionary *thread in
         [YTJson findAll:@"commentThreadRenderer" in:json limit:200000]) {
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        for (NSDictionary *view in [YTJson findAll:@"commentViewModel"
                                                in:thread limit:600]) {
            NSString *key = [YTJson textIn:view key:@"toolbarStateKey"];
            if ([key length] > 0) {
                [entry setObject:key forKey:@"key"];
                break;
            }
        }
        [self collectCommentMarks:thread into:entry];
        [marks addObject:entry];
    }
    for (NSDictionary *payload in payloads) {
        NSDictionary *author = [YTJson objectIn:payload key:@"author"];
        NSDictionary *properties = [YTJson objectIn:payload key:@"properties"];
        NSString *text = [YTJson textIn:[YTJson objectIn:properties key:@"content"]
                                     key:@"content"];
        if ([text length] == 0) {
            continue;
        }
        NSString *name = [YTJson stringIn:author key:@"displayName" fallback:@""];
        if ([name length] > 0 && ![name hasPrefix:@"@"]) {
            name = [@"@" stringByAppendingString:name];
        }
        NSMutableDictionary *comment = [NSMutableDictionary dictionary];
        [comment setObject:name forKey:@"author"];
        [comment setObject:text forKey:@"text"];
        NSString *when = [YTJson textIn:properties key:@"publishedTime"];
        if (when != nil) { [comment setObject:when forKey:@"published"]; }
        NSString *avatar = [YTJson textIn:author key:@"avatarThumbnailUrl"];
        if ([avatar length] == 0) {
            NSDictionary *avatarNode = [YTJson objectIn:payload key:@"avatar"];
            NSDictionary *image = [YTJson objectIn:avatarNode key:@"image"];
            NSInteger best = -1;
            for (NSDictionary *source in [YTJson arrayIn:image key:@"sources"]) {
                NSString *url = [YTJson textIn:source key:@"url"];
                if ([url length] == 0) {
                    continue;
                }
                NSInteger area = [YTJson intIn:source key:@"width"] *
                                 [YTJson intIn:source key:@"height"];
                if ([avatar length] == 0 || area >= best) {
                    avatar = url;
                    best = area;
                }
            }
            if ([avatar length] == 0) {
                avatar = [YTJson thumbnailIn:avatarNode key:@"image" minWidth:88];
            }
        }
        if ([avatar length] > 0) { [comment setObject:avatar forKey:@"avatar"]; }
        NSString *identifier = [YTJson textIn:properties key:@"toolbarStateKey"];
        NSString *token = nil;
        for (NSDictionary *thread in threads) {
            NSString *key = [thread objectForKey:@"key"];
            if ([identifier length] > 0 && [key isEqualToString:identifier]) {
                token = [thread objectForKey:@"token"];
                break;
            }
        }
        if ([token length] == 0 && [comments count] < [threads count]) {
            token = [[threads objectAtIndex:[comments count]] objectForKey:@"token"];
        }
        if ([token length] > 0) {
            NSString *count = [YTJson textIn:[YTJson objectIn:payload key:@"toolbar"]
                                         key:@"replyCount"];
            [comment setObject:token forKey:@"replies"];
            if ([count length] > 0) {
                [comment setObject:count forKey:@"replyCount"];
            }
        }
        NSDictionary *mark = nil;
        for (NSDictionary *candidate in marks) {
            NSString *key = [candidate objectForKey:@"key"];
            if ([identifier length] > 0 && [key isEqualToString:identifier]) {
                mark = candidate;
                break;
            }
        }
        if (mark == nil && [comments count] < [marks count]) {
            mark = [marks objectAtIndex:[comments count]];
        }
        NSString *replyParams = [mark objectForKey:@"reply"];
        NSString *editParams = [mark objectForKey:@"edit"];
        if ([replyParams length] > 0) {
            [comment setObject:replyParams forKey:@"replyParams"];
        }
        if ([editParams length] > 0) {
            [comment setObject:editParams forKey:@"editParams"];
        }
        [comments addObject:comment];
        if ([comments count] >= 80) {
            break;
        }
    }
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    [result setObject:comments forKey:@"items"];
    NSString *next = [self listContinuationIn:json];
    if ([next length] == 0 && replies) {
        next = [self repliesContinuationIn:json];
    }
    if ([next length] == 0) {
        next = [self legacyContinuationIn:json];
    }
    if (next != nil) { [result setObject:next forKey:@"continuation"]; }
    NSUInteger canReply = 0;
    NSUInteger canEdit = 0;
    for (NSDictionary *comment in comments) {
        if ([[comment objectForKey:@"replyParams"] length] > 0) { canReply++; }
        if ([[comment objectForKey:@"editParams"] length] > 0)  { canEdit++; }
    }
    NSLog(@"[YouTube/Комментарий] Записей %lu, ответить можно %lu, "
          @"поправить своих %lu",
          (unsigned long)[comments count],
          (unsigned long)canReply, (unsigned long)canEdit);
    NSString *create = [self createParamsIn:json];
    if (create != nil) {
        [result setObject:create forKey:@"createParams"];
    } else {
        [self reportComposerShapeIn:json];
    }
    if ([comments count] == 0) {
        NSString *said = [self refusalTextIn:json];
        if ([said length] > 0) {
            [result setObject:said forKey:@"disabledMessage"];
            NSLog(@"[YouTube/Комментарий] Сервер о списке: %@", said);
        }
    }
    return result;
}
#pragma mark Отправка комментария
+ (NSString *)createParamsIn:(id)json {
    NSString *params = [YTJson findString:@"createCommentParams"
                                       in:json limit:200000];
    if ([params length] > 0) {
        return params;
    }
    NSDictionary *box = [YTJson findFirst:@"commentSimpleboxRenderer"
                                       in:json limit:200000];
    id submit = [box objectForKey:@"submitButton"];
    NSString *guess = [self paramsLikeIn:submit depth:8];
    if (guess != nil) {
        NSLog(@"[YouTube/Комментарий] Метка взята по форме, длина %lu",
              (unsigned long)[guess length]);
    }
    return guess;
}
+ (NSString *)paramsLikeIn:(id)node depth:(NSInteger)depth {
    if (depth <= 0 || node == nil) {
        return nil;
    }
    if ([node isKindOfClass:[NSArray class]]) {
        for (id item in node) {
            NSString *found = [self paramsLikeIn:item depth:depth - 1];
            if (found != nil) { return found; }
        }
        return nil;
    }
    if (![node isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    for (NSString *key in node) {
        id value = [node objectForKey:key];
        if ([key hasSuffix:@"Params"] &&
            ![key isEqualToString:@"trackingParams"] &&
            ![key isEqualToString:@"clickTrackingParams"] &&
            [value isKindOfClass:[NSString class]] &&
            [value length] > 0) {
            NSLog(@"[YouTube/Комментарий] Похоже на метку: %@ (%lu знаков)",
                  key, (unsigned long)[value length]);
            return value;
        }
    }
    for (NSString *key in node) {
        NSString *found = [self paramsLikeIn:[node objectForKey:key]
                                       depth:depth - 1];
        if (found != nil) { return found; }
    }
    return nil;
}
+ (void)dumpNode:(id)node path:(NSString *)path depth:(NSInteger)depth
            into:(NSMutableArray *)lines {
    if (depth <= 0 || [lines count] >= 40) {
        return;
    }
    if ([node isKindOfClass:[NSDictionary class]]) {
        for (NSString *key in node) {
            id value = [node objectForKey:key];
            NSString *here = [path length] > 0
                ? [NSString stringWithFormat:@"%@.%@", path, key] : key;
            if ([value isKindOfClass:[NSString class]]) {
                NSString *text = value;
                [lines addObject:[NSString stringWithFormat:@"%@ = %@%@", here,
                    [text length] > 40 ? [text substringToIndex:40] : text,
                    [text length] > 40 ? @"…" : @""]];
            } else if ([value isKindOfClass:[NSNumber class]]) {
                [lines addObject:[NSString stringWithFormat:@"%@ = %@", here, value]];
            } else {
                [self dumpNode:value path:here depth:depth - 1 into:lines];
            }
            if ([lines count] >= 40) { return; }
        }
        return;
    }
    if ([node isKindOfClass:[NSArray class]]) {
        NSUInteger index = 0;
        for (id item in node) {
            [self dumpNode:item
                      path:[NSString stringWithFormat:@"%@[%lu]", path,
                            (unsigned long)index++]
                     depth:depth - 1
                      into:lines];
            if ([lines count] >= 40) { return; }
        }
    }
}
+ (void)reportComposerShapeIn:(id)json {
    NSDictionary *box = [YTJson findFirst:@"commentSimpleboxRenderer"
                                       in:json limit:200000];
    if (box == nil) {
        NSLog(@"[YouTube/Комментарий] Поля ввода в ответе нет вовсе — "
              @"похоже, комментарии у ролика закрыты");
        return;
    }
    BOOL anonymous = [box objectForKey:@"prepareAccountEndpoint"] != nil;
    BOOL hasSubmit = [box objectForKey:@"submitButton"] != nil;
    NSLog(@"[YouTube/Комментарий] Поле ввода в ответе: кнопка отправки %@, "
          @"приглашение войти %@ → сервер считает нас %@",
          hasSubmit ? @"есть" : @"нет",
          anonymous ? @"есть" : @"нет",
          (anonymous && !hasSubmit) ? @"гостем" : @"вошедшими");
    if (anonymous) {
        NSLog(@"[YouTube/Комментарий] Куки сеанса: %@", [YTWebAuth sessionReport]);
    }
    if (hasSubmit) {
        NSMutableArray *lines = [NSMutableArray array];
        [self dumpNode:[box objectForKey:@"submitButton"]
                  path:@"submitButton" depth:8 into:lines];
        NSLog(@"[YouTube/Комментарий] Кнопка отправки, %lu строк:",
              (unsigned long)[lines count]);
        for (NSString *line in lines) {
            NSLog(@"[YouTube/Комментарий]   %@", line);
        }
    }
}
+ (NSString *)commentParamsForToken:(NSString *)token {
    if ([token length] == 0) {
        return nil;
    }
    NSDictionary *panel = [self postNext:
        [NSDictionary dictionaryWithObject:token forKey:@"continuation"]];
    NSString *params = [self createParamsIn:panel];
    NSLog(@"[YouTube/Комментарий] Метка из панели: %@",
          params != nil ? @"есть" : @"нет");
    if (params == nil) { [self reportComposerShapeIn:panel]; }
    return params;
}
+ (NSString *)liveChatTokenIn:(id)json {
    NSDictionary *chat = [YTJson findFirst:@"liveChatRenderer" in:json limit:200000];
    if (chat == nil) {
        return nil;
    }
    for (NSDictionary *step in [YTJson arrayIn:chat key:@"continuations"]) {
        NSDictionary *reload = [YTJson findFirst:@"reloadContinuationData"
                                              in:step limit:2000];
        NSString *token = [YTJson stringIn:reload key:@"continuation"];
        if ([token length] > 0) {
            return token;
        }
    }
    return nil;
}
+ (NSString *)liveChatTextIn:(NSDictionary *)said {
    NSMutableString *text = [NSMutableString string];
    for (NSDictionary *run in [YTJson arrayIn:[said objectForKey:@"message"] key:@"runs"]) {
        NSString *piece = [YTJson stringIn:run key:@"text"];
        if ([piece length] > 0) {
            [text appendString:piece];
            continue;
        }
        NSDictionary *emoji = [run objectForKey:@"emoji"];
        if (![emoji isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSString *sign = [YTJson stringIn:emoji key:@"emojiId"];
        if ([sign length] > 4) {
            NSArray *shortcuts = [YTJson arrayIn:emoji key:@"shortcuts"];
            sign = ([shortcuts count] > 0) ? [shortcuts objectAtIndex:0] : @"";
        }
        if ([sign length] > 0) {
            [text appendString:sign];
        }
    }
    return text;
}
+ (NSDictionary *)liveChat:(NSString *)token {
    if ([token length] == 0) {
        return nil;
    }
    NSDictionary *json = [self post:@"live_chat/get_live_chat"
                               body:[NSDictionary dictionaryWithObject:token
                                                                forKey:@"continuation"]
                             client:@"WEB"
                          authorize:NO
                                ttl:0];
    if (json == nil) {
        return nil;
    }
    NSDictionary *feed = [YTJson findFirst:@"liveChatContinuation" in:json limit:200000];
    if (feed == nil) {
        return nil;
    }
    NSMutableDictionary *page = [NSMutableDictionary dictionary];
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *action in [YTJson arrayIn:feed key:@"actions"]) {
        NSDictionary *add = [YTJson findFirst:@"addBannerToLiveChatCommand"
                                           in:action limit:2000];
        if (add == nil) {
            continue;
        }
        NSDictionary *said = [YTJson findFirst:@"liveChatTextMessageRenderer"
                                            in:add limit:4000];
        if (said == nil) {
            continue;
        }
        NSString *who = [YTJson textIn:[said objectForKey:@"authorName"] key:@"simpleText"];
        NSString *what = [self liveChatTextIn:said];
        if ([what length] > 0) {
            [page setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                (who != nil ? who : @""), @"author",
                what, @"text",
                nil] forKey:@"banner"];
        }
    }
    for (NSDictionary *action in [YTJson arrayIn:feed key:@"actions"]) {
        NSDictionary *add = [YTJson findFirst:@"addChatItemAction" in:action limit:2000];
        if (add == nil) {
            continue;
        }
        NSDictionary *said = [YTJson findFirst:@"liveChatTextMessageRenderer"
                                            in:add limit:2000];
        if (said == nil) {
            continue;
        }
        NSString *author = [YTJson textIn:[said objectForKey:@"authorName"] key:@"simpleText"];
        if ([author length] == 0) {
            author = [YTJson textIn:said key:@"authorName"];
        }
        NSString *text = [self liveChatTextIn:said];
        if ([text length] == 0) {
            continue;
        }
        NSString *avatar = nil;
        NSArray *pictures = [YTJson arrayIn:[said objectForKey:@"authorPhoto"]
                                        key:@"thumbnails"];
        if ([pictures count] > 0) {
            avatar = [YTJson stringIn:[pictures objectAtIndex:0] key:@"url"];
        }
        NSMutableDictionary *item = [NSMutableDictionary dictionary];
        [item setObject:(author != nil ? author : @"") forKey:@"author"];
        [item setObject:text forKey:@"text"];
        [item setObject:[NSNumber numberWithBool:YES] forKey:@"isChat"];
        if ([avatar length] > 0) {
            [item setObject:avatar forKey:@"avatar"];
        }
        NSString *stamp = [YTJson stringIn:said key:@"id"];
        if ([stamp length] > 0) {
            [item setObject:stamp forKey:@"id"];
        }
        [items addObject:item];
    }
    [page setObject:items forKey:@"items"];
    NSTimeInterval wait = 10.0;
    for (NSDictionary *step in [YTJson arrayIn:feed key:@"continuations"]) {
        NSDictionary *data = [YTJson findFirst:@"invalidationContinuationData"
                                            in:step limit:2000];
        if (data == nil) {
            data = [YTJson findFirst:@"timedContinuationData" in:step limit:2000];
        }
        if (data == nil) {
            data = [YTJson findFirst:@"reloadContinuationData" in:step limit:2000];
        }
        NSString *next = [YTJson stringIn:data key:@"continuation"];
        if ([next length] == 0) {
            continue;
        }
        [page setObject:next forKey:@"token"];
        id timeout = [data objectForKey:@"timeoutMs"];
        if ([timeout respondsToSelector:@selector(doubleValue)]) {
            NSTimeInterval said = [timeout doubleValue] / 1000.0;
            if (said > 1.0) {
                wait = MIN(30.0, said);
            }
        }
        break;
    }
    [page setObject:[NSNumber numberWithDouble:wait] forKey:@"wait"];
    return page;
}
+ (NSDictionary *)jsonAfterMarker:(NSString *)marker in:(NSString *)page {
    NSRange found = [page rangeOfString:marker];
    if (found.location == NSNotFound) {
        return nil;
    }
    NSUInteger at = found.location + found.length;
    NSUInteger length = [page length];
    while (at < length && [page characterAtIndex:at] != '{') {
        unichar sign = [page characterAtIndex:at];
        if (sign == ';' || sign == '<') {
            return nil;
        }
        at++;
    }
    if (at >= length) {
        return nil;
    }
    NSUInteger start = at;
    NSInteger depth = 0;
    BOOL inString = NO;
    BOOL escaped = NO;
    for (NSUInteger i = start; i < length; i++) {
        unichar sign = [page characterAtIndex:i];
        if (inString) {
            if (escaped) {
                escaped = NO;
            } else if (sign == 0x5c) {
                escaped = YES;
            } else if (sign == '"') {
                inString = NO;
            }
            continue;
        }
        if (sign == '"') {
            inString = YES;
        } else if (sign == '{') {
            depth++;
        } else if (sign == '}') {
            depth--;
            if (depth == 0) {
                NSString *slice = [page substringWithRange:
                    NSMakeRange(start, i - start + 1)];
                return [YTJson parse:[slice dataUsingEncoding:NSUTF8StringEncoding]];
            }
        }
    }
    return nil;
}
+ (NSArray *)liveChatFiltersForVideo:(NSString *)videoId {
    if ([videoId length] == 0) {
        return nil;
    }
    NSString *address = [NSString stringWithFormat:
        @"https://www.youtube.com/live_chat?v=%@&is_popout=1", videoId];
    NSMutableURLRequest *request =
        YTRequest(address, NSURLRequestUseProtocolCachePolicy, 20.0);
    if (request == nil) {
        return nil;
    }
    YTHttpResponse *response = [YTHttp send:request bodyLimit:(4 * 1024 * 1024)];
    if ([response error] != nil || [[response body] length] == 0) {
        return nil;
    }
    NSString *page = [[NSString alloc] initWithData:[response body]
                                           encoding:NSUTF8StringEncoding];
    if ([page length] == 0) {
        return nil;
    }
    NSDictionary *data = [self jsonAfterMarker:@"ytInitialData" in:page];
    if (data == nil) {
        return nil;
    }
    NSDictionary *menu = [YTJson findFirst:@"sortFilterSubMenuRenderer"
                                        in:data limit:200000];
    NSArray *items = [YTJson arrayIn:menu key:@"subMenuItems"];
    if ([items count] < 2) {
        return nil;
    }
    NSMutableArray *filters = [NSMutableArray array];
    for (NSDictionary *item in items) {
        NSDictionary *reload = [YTJson findFirst:@"reloadContinuationData"
                                              in:item limit:2000];
        NSString *token = [YTJson stringIn:reload key:@"continuation"];
        if ([token length] == 0) {
            continue;
        }
        [filters addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            token, @"token",
            ([YTJson stringIn:item key:@"title"] ?: @""), @"serverTitle",
            nil]];
    }
    return ([filters count] >= 2) ? filters : nil;
}
+ (NSString *)commentsTokenIn:(id)json {
    for (NSDictionary *panel in
            [YTJson findAll:@"engagementPanelSectionListRenderer" in:json limit:200000]) {
        NSString *identifier = [YTJson stringIn:panel key:@"panelIdentifier"];
        if ([identifier length] == 0) {
            identifier = [YTJson stringIn:panel key:@"targetId"];
        }
        if (![identifier isEqualToString:@"engagement-panel-comments-section"] &&
            ![identifier isEqualToString:@"comment-item-section"]) {
            continue;
        }
        NSDictionary *command = [YTJson findFirst:@"continuationCommand"
                                               in:panel limit:20000];
        NSString *token = [YTJson textIn:command key:@"token"];
        if ([token length] > 0) {
            return token;
        }
    }
    return nil;
}
+ (NSString *)commentParamsForVideo:(NSString *)videoId {
    if ([videoId length] == 0) {
        return nil;
    }
    NSDictionary *page = [self postNext:
        [NSDictionary dictionaryWithObject:videoId forKey:@"videoId"]];
    NSString *token = [self commentsTokenIn:page];
    if ([token length] == 0) {
        NSLog(@"[YouTube/Комментарий] Панели комментариев у ролика нет");
        return nil;
    }
    return [self commentParamsForToken:token];
}
+ (BOOL)commentAccepted:(NSDictionary *)json {
    if (json == nil) {
        return NO;
    }
    for (NSDictionary *result in [YTJson findAll:@"actionResult" in:json limit:20000]) {
        NSString *status = [YTJson stringIn:result key:@"status"];
        if ([status isEqualToString:@"STATUS_SUCCEEDED"]) {
            return YES;
        }
        if ([status length] > 0) {
            NSLog(@"[YouTube/Комментарий] Сервер о записи: %@", status);
            return NO;
        }
    }
    if ([YTJson findFirst:@"commentEntityPayload" in:json limit:20000] != nil ||
        [YTJson findFirst:@"createCommentAction" in:json limit:20000] != nil) {
        return YES;
    }
    return NO;
}
+ (NSString *)refusalTextIn:(NSDictionary *)json {
    if (json == nil) {
        return nil;
    }
    NSArray *renderers = [NSArray arrayWithObjects:
        @"notificationTextRenderer", @"alertRenderer", @"messageRenderer",
        @"confirmDialogRenderer", @"backstagePostDialogRenderer", nil];
    NSArray *fields = [NSArray arrayWithObjects:
        @"successResponseText", @"errorMessage", @"text", @"title",
        @"message", @"dialogMessage", nil];
    for (NSDictionary *node in [YTJson findAllOfAny:renderers in:json limit:20000]) {
        for (NSString *field in fields) {
            NSString *said = [YTJson renderedText:node key:field];
            if ([said length] > 0) {
                return said;
            }
        }
    }
    return nil;
}
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params {
    return [self postComment:text video:videoId params:params
                       token:nil reason:NULL];
}
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params
             reason:(NSString **)reason {
    return [self postComment:text video:videoId params:params
                       token:nil reason:reason];
}
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params
              token:(NSString *)commentsToken
             reason:(NSString **)reason {
    if (reason != NULL) { *reason = nil; }
    if ([text length] == 0 || [videoId length] == 0) {
        return NO;
    }
    if (![YTAuth isSignedIn] && ![YTWebAuth isSignedIn]) {
        NSLog(@"[YouTube/Комментарий] Не вошли — писать нечем");
        if (reason != NULL) { *reason = YTLoc(@"Не выполнен вход."); }
        return NO;
    }
    NSString *create = params;
    if ([create length] == 0 && [commentsToken length] > 0) {
        create = [self commentParamsForToken:commentsToken];
    }
    if ([create length] == 0 && [commentsToken length] == 0) {
        create = [self commentParamsForVideo:videoId];
    }
    if ([create length] == 0) {
        NSLog(@"[YouTube/Комментарий] Метки нет — сервер писать не даёт");
        if (reason != NULL) {
            *reason = YTLoc(@"YouTube не дал разрешения на запись: "
                            @"у этого ролика комментарии могут быть отключены.");
        }
        return NO;
    }
    return [self sendComment:text
                          to:@"comment/create_comment"
                       field:@"createCommentParams"
                      params:create
                        note:videoId
                      reason:reason];
}
+ (BOOL)sendComment:(NSString *)text
                 to:(NSString *)endpoint
              field:(NSString *)field
             params:(NSString *)params
               note:(NSString *)note
             reason:(NSString **)reason {
    if ([text length] == 0 || [params length] == 0) {
        return NO;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:text forKey:@"commentText"];
    [body setObject:params forKey:field];
    NSArray *clients = [NSArray arrayWithObjects:@"TVHTML5", @"MWEB", @"WEB", nil];
    for (NSString *client in clients) {
        BOOL tv = [client isEqualToString:@"TVHTML5"];
        if (tv && ![YTAuth isSignedIn]) { continue; }
        if (!tv && ![YTWebAuth isSignedIn]) { continue; }
        NSDictionary *json = [self post:endpoint
                                   body:body
                                 client:client
                              authorize:tv
                                    ttl:0];
        if ([self commentAccepted:json]) {
            NSLog(@"[YouTube/Комментарий] %@: принят к %@ клиентом %@",
                  endpoint, note, client);
            return YES;
        }
        NSString *said = [self refusalTextIn:json];
        if (reason != NULL && [said length] > 0) { *reason = said; }
        NSLog(@"[YouTube/Комментарий] %@ отказал (%@)%@", client,
              json != nil ? @"ответ без успеха" : @"нет ответа",
              [said length] > 0
                  ? [NSString stringWithFormat:@": %@", said] : @"");
        if (!tv) {
            NSLog(@"[YouTube/Комментарий] Куки сеанса: %@",
                  [YTWebAuth sessionReport]);
        }
    }
    return NO;
}
+ (BOOL)replyComment:(NSString *)text
              params:(NSString *)params
              reason:(NSString **)reason {
    return [self sendComment:text
                          to:@"comment/create_comment_reply"
                       field:@"createReplyParams"
                      params:params
                        note:@"ответ"
                      reason:reason];
}
+ (BOOL)editComment:(NSString *)text
             params:(NSString *)params
             reason:(NSString **)reason {
    return [self sendComment:text
                          to:@"comment/update_comment"
                       field:@"updateCommentParams"
                      params:params
                        note:@"правка"
                      reason:reason];
}
#pragma mark Потоки
+ (BOOL)playerHasStreams:(NSDictionary *)json {
    NSDictionary *streaming = [YTJson objectIn:json key:@"streamingData"];
    if (streaming == nil) {
        return NO;
    }
    NSArray *lists = [NSArray arrayWithObjects:
        [YTJson arrayIn:streaming key:@"adaptiveFormats"],
        [YTJson arrayIn:streaming key:@"formats"],
        nil];
    for (NSArray *list in lists) {
        for (NSDictionary *format in list) {
            if ([[YTJson textIn:format key:@"url"] length] > 0) {
                return YES;
            }
        }
    }
    return NO;
}
+ (BOOL)playerHasAdaptiveStreams:(NSDictionary *)json {
    NSDictionary *streaming = [YTJson objectIn:json key:@"streamingData"];
    for (NSDictionary *format in [YTJson arrayIn:streaming key:@"adaptiveFormats"]) {
        if ([[YTJson textIn:format key:@"url"] length] > 0) {
            return YES;
        }
    }
    return NO;
}
+ (NSString *)streamNote:(NSDictionary *)json {
    NSDictionary *streaming = [YTJson objectIn:json key:@"streamingData"];
    if (streaming == nil) {
        return @"без потоков";
    }
    NSUInteger ready = 0;
    NSUInteger sealed = 0;
    NSUInteger total = 0;
    NSArray *lists = [NSArray arrayWithObjects:
        [YTJson arrayIn:streaming key:@"adaptiveFormats"],
        [YTJson arrayIn:streaming key:@"formats"],
        nil];
    for (NSArray *list in lists) {
        for (NSDictionary *format in list) {
            total++;
            if ([[YTJson textIn:format key:@"url"] length] > 0) {
                ready++;
            } else if ([[YTJson textIn:format key:@"signatureCipher"] length] > 0) {
                sealed++;
            }
        }
    }
    return [NSString stringWithFormat:@"дорожек %lu: готовых %lu, шифрованных %lu%@",
        (unsigned long)total, (unsigned long)ready, (unsigned long)sealed,
        [YTJson textIn:streaming key:@"serverAbrStreamingUrl"] != nil ? @", подача SABR" : @""];
}
+ (NSString *)sessionBinding {
    @synchronized ([YTApi class]) {
        if ([YTSessionDatasyncId length] > 0) {
            return YTSessionDatasyncId;
        }
        if ([YTSessionVisitorData length] > 0) {
            return YTSessionVisitorData;
        }
    }
    return nil;
}
+ (BOOL)isBotGate:(NSDictionary *)playerResponse {
    NSDictionary *status = [YTJson objectIn:playerResponse key:@"playabilityStatus"];
    return [[YTJson stringIn:status key:@"status" fallback:@""]
        isEqualToString:@"LOGIN_REQUIRED"];
}
+ (BOOL)isUpcomingBroadcast:(NSDictionary *)json {
    if (json == nil) {
        return NO;
    }
    NSString *state = [YTJson stringIn:[YTJson objectIn:json key:@"playabilityStatus"]
                                   key:@"status"
                              fallback:@""];
    return [state isEqualToString:@"LIVE_STREAM_OFFLINE"];
}
+ (NSString *)playabilityReason:(NSDictionary *)json {
    if (json == nil) {
        return @"пустой ответ";
    }
    NSDictionary *status = [YTJson objectIn:json key:@"playabilityStatus"];
    if (status == nil) {
        return @"нет streamingData";
    }
    NSString *state = [YTJson stringIn:status key:@"status" fallback:@"?"];
    NSString *reason = [YTJson textIn:status key:@"reason"];
    return reason != nil
        ? [NSString stringWithFormat:@"%@: %@", state, reason]
        : state;
}
+ (NSDictionary *)offlineSlateIn:(NSDictionary *)json {
    return [YTJson findFirst:@"liveStreamOfflineSlateRenderer"
                          in:json limit:200000];
}
+ (NSString *)offlineSlateTextIn:(NSDictionary *)json {
    NSDictionary *slate = [self offlineSlateIn:json];
    NSString *main = [YTJson renderedText:slate key:@"mainText"];
    NSString *under = [YTJson renderedText:slate key:@"subtitleText"];
    if ([main length] > 0 && [under length] > 0) {
        return [NSString stringWithFormat:@"%@\n%@", main, under];
    }
    return [main length] > 0 ? main : under;
}
+ (NSTimeInterval)scheduledStartIn:(NSDictionary *)json {
    NSDictionary *slate = [self offlineSlateIn:json];
    NSString *seconds = [YTJson stringIn:slate key:@"scheduledStartTime"];
    if ([seconds length] > 0) {
        NSTimeInterval when = [seconds doubleValue];
        if (when > 0) {
            return when;
        }
    }
    NSDictionary *details = [YTJson objectIn:
        [YTJson objectIn:
            [YTJson objectIn:json key:@"microformat"]
            key:@"playerMicroformatRenderer"]
        key:@"liveBroadcastDetails"];
    NSString *stamp = [YTJson stringIn:details key:@"startTimestamp"];
    if ([stamp length] >= 19) {
        NSInteger year = [[stamp substringWithRange:NSMakeRange(0, 4)] integerValue];
        NSInteger month = [[stamp substringWithRange:NSMakeRange(5, 2)] integerValue];
        NSInteger day = [[stamp substringWithRange:NSMakeRange(8, 2)] integerValue];
        NSInteger hour = [[stamp substringWithRange:NSMakeRange(11, 2)] integerValue];
        NSInteger minute = [[stamp substringWithRange:NSMakeRange(14, 2)] integerValue];
        NSInteger second = [[stamp substringWithRange:NSMakeRange(17, 2)] integerValue];
        NSDateComponents *parts = [[NSDateComponents alloc] init];
        [parts setYear:year];
        [parts setMonth:month];
        [parts setDay:day];
        [parts setHour:hour];
        [parts setMinute:minute];
        [parts setSecond:second];
        NSCalendar *calendar =
            [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
        [calendar setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
        NSDate *date = [calendar dateFromComponents:parts];
        if (date != nil) {
            NSTimeInterval when = [date timeIntervalSince1970];
            NSString *zone = [stamp substringFromIndex:19];
            if ([zone length] >= 6 &&
                ([zone characterAtIndex:0] == '+' || [zone characterAtIndex:0] == '-')) {
                NSInteger zoneHour = [[zone substringWithRange:NSMakeRange(1, 2)] integerValue];
                NSInteger zoneMinute = [[zone substringWithRange:NSMakeRange(4, 2)] integerValue];
                NSInteger shift = zoneHour * 3600 + zoneMinute * 60;
                when += ([zone characterAtIndex:0] == '+') ? -shift : shift;
            }
            return when;
        }
    }
    return 0;
}
+ (NSString *)sessionVisitorData:(NSString *)videoId {
    @synchronized ([YTApi class]) {
        if ([YTSessionVisitorData length] > 0) {
            return YTSessionVisitorData;
        }
        NSString *fetched = [self fetchFreshVisitorData:videoId];
        if ([fetched length] > 0) {
            YTSessionVisitorData = [fetched copy];
            return YTSessionVisitorData;
        }
    }
    NSString *decoded = [YTFallbackVisitorData
        stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    return decoded ?: YTFallbackVisitorData;
}
+ (void)invalidateVisitorData {
    @synchronized ([YTApi class]) {
        YTSessionVisitorData = nil;
    }
}
+ (NSDictionary *)iosPlayerResponse:(NSString *)videoId {
    return [self iosPlayerResponse:videoId authorize:NO];
}
+ (NSDictionary *)iosPlayerResponse:(NSString *)videoId authorize:(BOOL)authorize {
    if ([videoId length] == 0) {
        return nil;
    }
    NSMutableDictionary *client = [NSMutableDictionary dictionary];
    [client setObject:@"IOS" forKey:@"clientName"];
    [client setObject:YTIosVersion forKey:@"clientVersion"];
    [client setObject:@"Apple" forKey:@"deviceMake"];
    [client setObject:@"iPhone16,2" forKey:@"deviceModel"];
    [client setObject:@"iOS" forKey:@"osName"];
    [client setObject:@"18.0" forKey:@"osVersion"];
    [client setObject:[self hl] forKey:@"hl"];
    [client setObject:[self gl] forKey:@"gl"];
    NSMutableDictionary *headers = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        YTIosUserAgent, @"User-Agent",
        @"5", @"X-YouTube-Client-Name",
        YTIosVersion, @"X-YouTube-Client-Version",
        nil];
    if (authorize) {
        NSString *token = [YTAuth accessToken];
        if ([token length] == 0) {
            return nil;
        }
        [headers setObject:[@"Bearer " stringByAppendingString:token]
                    forKey:@"Authorization"];
        NSString *visitorData = [self sessionVisitorData:videoId];
        if ([visitorData length] > 0) {
            [client setObject:visitorData forKey:@"visitorData"];
            [headers setObject:visitorData forKey:@"X-Goog-Visitor-Id"];
        }
    }
    NSDictionary *payload = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObject:client forKey:@"client"], @"context",
        videoId, @"videoId",
        [NSNumber numberWithBool:YES], @"contentCheckOk",
        [NSNumber numberWithBool:YES], @"racyCheckOk",
        nil];
    return [self postPlayerPayload:payload headers:headers];
}
+ (void)captureVisitorData:(NSDictionary *)json {
    NSDictionary *context = [YTJson objectIn:json key:@"responseContext"];
    NSString *datasync = [YTJson textIn:
        [YTJson objectIn:context key:@"mainAppWebResponseContext"] key:@"datasyncId"];
    if ([datasync length] > 0) {
        NSRange bar = [datasync rangeOfString:@"|"];
        if (bar.location != NSNotFound) {
            datasync = [datasync substringToIndex:bar.location];
        }
        @synchronized ([YTApi class]) {
            if (![datasync isEqualToString:YTSessionDatasyncId]) {
                YTSessionDatasyncId = [datasync copy];
                NSLog(@"[YouTube/Плеер] Привязка сеанса: учётная запись");
            }
        }
    }
    NSString *visitorData = [YTJson textIn:context key:@"visitorData"];
    if ([visitorData length] == 0) {
        return;
    }
    @synchronized ([YTApi class]) {
        if ([YTSessionVisitorData length] == 0) {
            YTSessionVisitorData = [visitorData copy];
        }
    }
}
+ (NSString *)fetchFreshVisitorData:(NSString *)videoId {
    if ([videoId length] == 0) {
        return nil;
    }
    NSMutableDictionary *client = [NSMutableDictionary dictionary];
    [client setObject:@"WEB" forKey:@"clientName"];
    [client setObject:YTVisitorSeedVersion forKey:@"clientVersion"];
    [client setObject:[self hl] forKey:@"hl"];
    [client setObject:[self gl] forKey:@"gl"];
    NSDictionary *payload = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObject:client forKey:@"client"], @"context",
        videoId, @"videoId",
        [NSNumber numberWithBool:YES], @"contentCheckOk",
        [NSNumber numberWithBool:YES], @"racyCheckOk",
        nil];
    NSDictionary *json = [self postPlayerPayload:payload
                                         headers:[NSDictionary dictionaryWithObjectsAndKeys:
                                                     YTWebUserAgent, @"User-Agent",
                                                     @"1", @"X-YouTube-Client-Name",
                                                     YTVisitorSeedVersion, @"X-YouTube-Client-Version",
                                                     nil]];
    return [YTJson textIn:[YTJson objectIn:json key:@"responseContext"] key:@"visitorData"];
}
+ (NSDictionary *)shortsPlayerResponse:(NSString *)videoId {
    return [self shortsPlayerResponse:videoId gate:NULL];
}
+ (NSDictionary *)shortsPlayerResponse:(NSString *)videoId gate:(BOOL *)gate {
    if (gate != NULL) {
        *gate = NO;
    }
    if ([videoId length] == 0) {
        return nil;
    }
    NSDictionary *main = [self playerResponse:videoId];
    if ([self playerHasStreams:main] ||
        [YTJson textIn:[YTJson objectIn:main key:@"streamingData"]
                   key:@"serverAbrStreamingUrl"] != nil) {
        NSLog(@"[YouTube/Shorts] %@: поток общим путём (%@)",
              videoId, [self streamNote:main]);
        return main;
    }
    NSArray *attempts = [NSArray arrayWithObjects:@"ANDROID", @"WEB", @"WEB-AUTH", nil];
    for (NSString *attempt in attempts) {
        BOOL authorize = [attempt isEqualToString:@"WEB-AUTH"];
        NSString *client = authorize ? @"WEB" : attempt;
        if (authorize && ![YTAuth isSignedIn]) {
            continue;
        }
        NSMutableDictionary *body = [NSMutableDictionary dictionary];
        [body setObject:videoId forKey:@"videoId"];
        [body setObject:[NSNumber numberWithBool:YES] forKey:@"contentCheckOk"];
        [body setObject:[NSNumber numberWithBool:YES] forKey:@"racyCheckOk"];
        if ([client isEqualToString:@"WEB"]) {
            NSDictionary *context = [NSDictionary dictionaryWithObject:
                [NSDictionary dictionaryWithObject:@"HTML5_PREF_WANTS"
                                            forKey:@"html5Preference"]
                                                                forKey:@"contentPlaybackContext"];
            [body setObject:context forKey:@"playbackContext"];
        }
        NSDictionary *json = [self shortsPost:@"player"
                                         body:body
                                       client:client
                                    authorize:authorize];
        if ([[self shortsUrlIn:json] length] > 0) {
            NSLog(@"[YouTube/Shorts] %@: поток от %@%@", videoId, client,
                  authorize ? @" с токеном" : @" без токена");
            return json;
        }
        NSLog(@"[YouTube/Shorts] %@: %@%@ без потока (%@)", videoId, client,
              authorize ? @" с токеном" : @"", [self playabilityReason:json]);
        if (gate != NULL && [self isBotGate:json]) {
            *gate = YES;
        }
    }
    if (gate != NULL && [self isBotGate:main]) {
        *gate = YES;
    }
    return nil;
}
+ (NSString *)shortsUrlIn:(NSDictionary *)playerResponse {
    NSArray *formats = [YTJson arrayIn:[YTJson objectIn:playerResponse key:@"streamingData"]
                                   key:@"formats"];
    NSString *best = nil;
    NSInteger bestHeight = -1;
    NSString *tallest = nil;
    NSInteger tallestHeight = -1;
    NSInteger preferred = [YTSettings preferredHeight];
    for (NSDictionary *format in formats) {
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
        if (height > tallestHeight) {
            tallestHeight = height;
            tallest = url;
        }
        if (preferred > 0 && height <= preferred && height > bestHeight) {
            bestHeight = height;
            best = url;
        }
    }
    return best != nil ? best : tallest;
}
+ (NSDictionary *)shortsPlayback:(NSString *)videoId {
    BOOL gate = NO;
    NSDictionary *json = [self shortsPlayerResponse:videoId gate:&gate];
    if (json == nil) {
        return gate
            ? [NSDictionary dictionaryWithObject:[NSNumber numberWithBool:YES]
                                          forKey:@"botGate"]
            : nil;
    }
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSString *progressive = [self shortsUrlIn:json];
    if ([progressive length] > 0) {
        [result setObject:progressive forKey:@"url"];
    }
    [result setObject:json forKey:@"player"];
    NSDictionary *details = [YTJson objectIn:json key:@"videoDetails"];
    NSString *title = [YTJson textIn:details key:@"title"];
    NSString *author = [YTJson textIn:details key:@"author"];
    NSDictionary *microformat = [YTJson findFirst:@"playerMicroformatRenderer"
                                               in:json limit:2000];
    NSString *owner = [YTJson textIn:microformat key:@"ownerChannelName"];
    if (owner != nil) { author = owner; }
    if (title != nil)  { [result setObject:title forKey:@"title"]; }
    if (author != nil) { [result setObject:author forKey:@"channelTitle"]; }
    NSString *channelId = [YTJson textIn:details key:@"channelId"];
    if (channelId != nil) { [result setObject:channelId forKey:@"channelId"]; }
    return result;
}
+ (NSDictionary *)shortsDetails:(NSString *)videoId known:(NSDictionary *)known {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSDictionary *state = [self watchState:videoId];
    for (NSString *key in state) {
        [result setObject:[state objectForKey:key] forKey:key];
    }
    NSArray *wanted = [NSArray arrayWithObjects:
        @"likes", @"comments", @"channelThumbnail", @"commentsToken",
        @"channelTitle", @"subscribers", @"title", nil];
    BOOL missing = NO;
    for (NSString *key in wanted) {
        if ([result objectForKey:key] == nil && [known objectForKey:key] == nil) {
            missing = YES;
            break;
        }
    }
    if (missing) {
        NSDictionary *details = [self videoDetails:videoId playlist:nil];
        for (NSString *key in wanted) {
            id value = [details objectForKey:key];
            if (value != nil && [result objectForKey:key] == nil &&
                [known objectForKey:key] == nil) {
                [result setObject:value forKey:key];
            }
        }
        NSLog(@"[YouTube/Shorts] %@: добрали со страницы ролика — "
              @"лайки %@, комментарии %@, кружок %@",
              videoId,
              [result objectForKey:@"likes"] ?: @"нет",
              [result objectForKey:@"comments"] ?: @"нет",
              [result objectForKey:@"channelThumbnail"] != nil ? @"есть" : @"нет");
    }
    return result;
}
+ (NSString *)mediaUserAgent {
    @synchronized ([YTApi class]) {
        if ([YTStreamUserAgent length] > 0) {
            return YTStreamUserAgent;
        }
    }
    return YTAndroidVrUserAgent;
}
+ (void)setStreamUserAgent:(NSString *)userAgent binding:(NSString *)binding {
    @synchronized ([YTApi class]) {
        YTStreamUserAgent = [userAgent copy];
        YTStreamBinding = [binding copy];
        if ([userAgent isEqualToString:YTVisionUserAgent]) {
            YTStreamClient = @"VISIONOS";
        } else if ([userAgent isEqualToString:YTAndroidVrUserAgent]) {
            YTStreamClient = @"ANDROID_VR";
        } else if ([userAgent isEqualToString:YTTvUserAgent]) {
            YTStreamClient = @"TVHTML5";
        } else if ([userAgent isEqualToString:YTIosUserAgent]) {
            YTStreamClient = @"IOS";
        } else {
            YTStreamClient = @"TVHTML5";
        }
    }
}
+ (NSDictionary *)streamClientInfo {
    NSString *client = nil;
    @synchronized ([YTApi class]) {
        client = [YTStreamClient copy];
    }
    if ([client isEqualToString:@"VISIONOS"]) {
        return [NSDictionary dictionaryWithObjectsAndKeys:
            @"101", @"number", YTVisionVersion, @"version",
            @"visionOS", @"osName", @"1.0.2.21O209", @"osVersion",
            @"Apple", @"make", @"RealityDevice14,1", @"model", nil];
    }
    if ([client isEqualToString:@"ANDROID_VR"]) {
        return [NSDictionary dictionaryWithObjectsAndKeys:
            @"28", @"number", YTAndroidVrVersion, @"version",
            @"Android", @"osName", @"12L", @"osVersion",
            @"Oculus", @"make", @"Quest 3", @"model", nil];
    }
    if ([client isEqualToString:@"IOS"]) {
        return [NSDictionary dictionaryWithObjectsAndKeys:
            @"5", @"number", YTIosVersion, @"version",
            @"iOS", @"osName", @"18.3.2.22D82", @"osVersion",
            @"Apple", @"make", @"iPhone16,2", @"model", nil];
    }
    return [NSDictionary dictionaryWithObjectsAndKeys:
        [self clientNumber:@"TVHTML5"], @"number",
        [self clientVersion:@"TVHTML5"], @"version",
        @"Tizen", @"osName", @"5.0", @"osVersion",
        @"Samsung", @"make", @"SmartTV", @"model", nil];
}
+ (NSString *)probeSeenIp {
    NSString *videoId = nil;
    @synchronized ([YTApi class]) {
        videoId = YTStreamVideoId;
    }
    if ([videoId length] == 0) {
        return nil;
    }
    NSDictionary *streaming =
        [YTJson objectIn:[self iosPlayerResponse:videoId] key:@"streamingData"];
    NSArray *lists = [NSArray arrayWithObjects:
        [YTJson arrayIn:streaming key:@"adaptiveFormats"],
        [YTJson arrayIn:streaming key:@"formats"],
        nil];
    for (NSArray *list in lists) {
        for (NSDictionary *format in list) {
            NSString *url = [YTJson textIn:format key:@"url"];
            NSRange found = [url rangeOfString:@"&ip="];
            if (found.location == NSNotFound) {
                continue;
            }
            NSString *tail = [url substringFromIndex:NSMaxRange(found)];
            NSRange stop = [tail rangeOfString:@"&"];
            return stop.location == NSNotFound
                ? tail : [tail substringToIndex:stop.location];
        }
    }
    return nil;
}
+ (NSString *)streamBinding {
    @synchronized ([YTApi class]) {
        return YTStreamBinding;
    }
}
+ (NSDictionary *)postNext:(NSDictionary *)body {
    return [self post:@"next" body:body client:@"WEB" authorize:NO ttl:0];
}
+ (NSDictionary *)watchState:(NSString *)videoId {
    if ([videoId length] == 0 || ![YTAuth isSignedIn]) {
        return nil;
    }
    NSDictionary *json = [self post:@"next"
                               body:[NSDictionary dictionaryWithObject:videoId
                                                                forKey:@"videoId"]
                             client:@"TVHTML5"
                          authorize:YES
                                ttl:0];
    if (json == nil) {
        NSLog(@"[YouTube/Ролик] TV-клиент не сказал о лайке и подписке");
        return nil;
    }
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    NSDictionary *subscribe = [YTJson findFirst:@"subscribeButtonRenderer"
                                             in:json limit:6000];
    if (subscribe == nil) {
        subscribe = [YTJson findFirst:@"subscriptionStateEntity" in:json limit:6000];
    }
    if (subscribe != nil) {
        [state setObject:[NSNumber numberWithBool:
            [YTJson boolIn:subscribe key:@"subscribed"]] forKey:@"subscribed"];
        NSInteger bell = [self notificationsIn:subscribe];
        if (bell != YTNotificationsUnknown) {
            [state setObject:[NSNumber numberWithInteger:bell] forKey:@"notifications"];
        }
    }
    if ([state objectForKey:@"notifications"] == nil) {
        NSMutableDictionary *entities = [NSMutableDictionary dictionary];
        [self applySubscriptionEntitiesTo:entities from:json];
        NSNumber *bell = [entities objectForKey:@"notifications"];
        if (bell != nil) {
            [state setObject:bell forKey:@"notifications"];
        }
    }
    NSDictionary *like = [YTJson findFirst:@"likeButtonRenderer" in:json limit:6000];
    NSString *status = [YTJson textIn:like key:@"likeStatus"];
    if (status == nil) {
        NSDictionary *entity = [YTJson findFirst:@"likeStatusEntity" in:json limit:6000];
        status = [YTJson textIn:entity key:@"likeStatus"];
    }
    if (status != nil) {
        [state setObject:[NSNumber numberWithBool:
            [status isEqualToString:@"LIKE"]] forKey:@"liked"];
    }
    NSString *count = [YTJson renderedText:like key:@"likeCountText"];
    if ([count length] > 0) {
        [state setObject:count forKey:@"likes"];
    }
    NSDictionary *entry = [YTJson findFirst:@"commentsEntryPointRenderer"
                                         in:json limit:6000];
    if (entry == nil) {
        entry = [YTJson findFirst:@"commentsEntryPointHeaderRenderer"
                               in:json limit:6000];
    }
    NSString *comments = [YTJson renderedText:entry key:@"commentCount"];
    if ([comments length] > 0) {
        [state setObject:comments forKey:@"comments"];
    }
    NSDictionary *meta = [YTJson findFirst:@"videoMetadataRenderer" in:json limit:6000];
    NSString *heading = [YTJson renderedText:meta key:@"title"];
    if ([heading length] > 0) {
        [state setObject:heading forKey:@"title"];
    }
    NSArray *endpoints = [YTJson findAllOfAny:
        [NSArray arrayWithObjects:@"likeEndpoint", @"dislikeEndpoint", nil]
                                            in:json limit:6000];
    for (NSDictionary *endpoint in endpoints) {
        NSString *value = [YTJson textIn:endpoint key:@"likeParams"];
        if ([value length] > 0) { [state setObject:value forKey:@"likeParams"]; }
        value = [YTJson textIn:endpoint key:@"dislikeParams"];
        if ([value length] > 0) { [state setObject:value forKey:@"dislikeParams"]; }
        value = [YTJson textIn:endpoint key:@"removeLikeParams"];
        if ([value length] > 0) { [state setObject:value forKey:@"noneParams"]; }
    }
    NSArray *panels = [YTJson findAll:@"engagementPanelSectionListRenderer"
                                   in:json limit:6000];
    for (NSDictionary *panel in panels) {
        NSString *identifier = [YTJson textIn:panel key:@"panelIdentifier"];
        if (![identifier isEqualToString:@"comment-item-section"] &&
            ![identifier isEqualToString:@"engagement-panel-comments-section"]) {
            continue;
        }
        NSString *token = [self continuationIn:panel];
        if ([token length] > 0) {
            [state setObject:token forKey:@"commentsToken"];
        }
        break;
    }
    NSDictionary *owner = [YTJson findFirst:@"videoOwnerRenderer" in:json limit:6000];
    NSString *channel = [YTJson renderedText:owner key:@"title"];
    if ([channel length] > 0) {
        [state setObject:channel forKey:@"channelTitle"];
    }
    NSString *avatar = [YTJson thumbnailIn:owner key:@"thumbnail" minWidth:88];
    if ([avatar length] > 0) {
        [state setObject:avatar forKey:@"channelThumbnail"];
    }
    NSLog(@"[YouTube/Ролик] TV-клиент о ролике: лайк %@, подписка %@ (%@ / %@ комм.)",
          [state objectForKey:@"liked"] ? ([[state objectForKey:@"liked"] boolValue] ? @"да" : @"нет") : @"неизвестно",
          [state objectForKey:@"subscribed"] ? ([[state objectForKey:@"subscribed"] boolValue] ? @"да" : @"нет") : @"неизвестно",
          [state objectForKey:@"likes"] ?: @"—", [state objectForKey:@"comments"] ?: @"—");
    return [state count] > 0 ? state : nil;
}
+ (BOOL)rate:(NSString *)videoId as:(NSString *)action params:(NSString *)params {
    if ([videoId length] == 0 || ![YTAuth isSignedIn]) {
        return NO;
    }
    NSString *endpoint = @"like/removelike";
    if ([action isEqualToString:@"like"]) {
        endpoint = @"like/like";
    } else if ([action isEqualToString:@"dislike"]) {
        endpoint = @"like/dislike";
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:[NSDictionary dictionaryWithObject:videoId forKey:@"videoId"]
             forKey:@"target"];
    if ([params length] > 0) {
        [body setObject:params forKey:@"params"];
    }
    NSArray *clients = [NSArray arrayWithObjects:@"TVHTML5", @"MWEB", @"WEB", nil];
    for (NSString *client in clients) {
        NSDictionary *json = [self post:endpoint
                                   body:body
                                 client:client
                              authorize:YES
                                    ttl:0];
        if (json != nil) {
            NSLog(@"[YouTube/Оценка] %@ для %@: принята (%@)",
                  endpoint, videoId, client);
            return YES;
        }
        NSLog(@"[YouTube/Оценка] %@ для %@: отказ от %@", endpoint, videoId, client);
    }
    return NO;
}
+ (NSString *)savePlaylistIdFrom:(NSString *)playlistId {
    NSString *value = [playlistId stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceCharacterSet]];
    if ([value hasPrefix:@"VL"] && [value length] > 2) {
        return [value substringFromIndex:2];
    }
    return value;
}
+ (NSArray *)playlistSaveStates:(NSString *)videoId {
    if ([videoId length] == 0 || ![YTAuth isSignedIn]) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:[NSArray arrayWithObject:videoId] forKey:@"videoIds"];
    [body setObject:[NSNumber numberWithBool:NO] forKey:@"excludeWatchLater"];
    NSArray *clients = [NSArray arrayWithObjects:@"TVHTML5", @"MWEB", @"WEB", nil];
    for (NSString *client in clients) {
        NSDictionary *json = [self post:@"playlist/get_add_to_playlist"
                                   body:body
                                 client:client
                              authorize:YES
                                    ttl:0];
        NSArray *options = [YTJson findAll:@"playlistAddToOptionRenderer"
                                        in:json
                                     limit:16000];
        if ([options count] == 0) {
            NSLog(@"[YouTube/Плейлисты] Список для «Сохранить»: пусто от %@", client);
            continue;
        }
        NSMutableSet *seen = [NSMutableSet set];
        NSMutableArray *result = [NSMutableArray array];
        NSUInteger saved = 0;
        for (NSDictionary *option in options) {
            NSString *playlistId = [self savePlaylistIdFrom:
                [YTJson stringIn:option key:@"playlistId"]];
            if ([playlistId length] == 0 || [seen containsObject:playlistId]) {
                continue;
            }
            [seen addObject:playlistId];
            NSString *title = [YTJson renderedText:option key:@"title"];
            id mark = [option objectForKey:@"containsSelectedVideos"];
            BOOL contains = NO;
            if ([mark isKindOfClass:[NSString class]]) {
                contains = [mark caseInsensitiveCompare:@"ALL"] == NSOrderedSame
                        || [mark caseInsensitiveCompare:@"SOME"] == NSOrderedSame
                        || [mark caseInsensitiveCompare:@"true"] == NSOrderedSame;
            } else if ([mark respondsToSelector:@selector(boolValue)]) {
                contains = [mark boolValue];
            }
            if (contains) {
                saved++;
            }
            NSMutableDictionary *state = [NSMutableDictionary dictionary];
            [state setObject:playlistId forKey:@"playlistId"];
            [state setObject:([title length] > 0 ? title : playlistId) forKey:@"title"];
            [state setObject:[NSNumber numberWithBool:contains] forKey:@"contains"];
            [result addObject:state];
        }
        NSLog(@"[YouTube/Плейлисты] Для «Сохранить»: %lu от %@, с роликом %lu",
              (unsigned long)[result count], client, (unsigned long)saved);
        return result;
    }
    return nil;
}
+ (BOOL)setVideo:(NSString *)videoId saved:(BOOL)save inPlaylist:(NSString *)playlistId {
    if ([videoId length] == 0 || [playlistId length] == 0 || ![YTAuth isSignedIn]) {
        return NO;
    }
    NSString *target = [self savePlaylistIdFrom:playlistId];
    if ([target isEqualToString:@"LL"]) {
        return [self rate:videoId as:(save ? @"like" : @"none") params:nil];
    }
    NSMutableDictionary *action = [NSMutableDictionary dictionary];
    if (save) {
        [action setObject:@"ACTION_ADD_VIDEO" forKey:@"action"];
        [action setObject:videoId forKey:@"addedVideoId"];
    } else {
        [action setObject:@"ACTION_REMOVE_VIDEO_BY_VIDEO_ID" forKey:@"action"];
        [action setObject:videoId forKey:@"removedVideoId"];
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:target forKey:@"playlistId"];
    [body setObject:[NSArray arrayWithObject:action] forKey:@"actions"];
    NSArray *clients = [NSArray arrayWithObjects:@"TVHTML5", @"MWEB", @"WEB", nil];
    for (NSString *client in clients) {
        NSDictionary *json = [self post:@"browse/edit_playlist"
                                   body:body
                                 client:client
                              authorize:YES
                                    ttl:0];
        if (json != nil) {
            NSLog(@"[YouTube/Плейлисты] %@ %@ %@: принято (%@)",
                  videoId, save ? @"в" : @"из", target, client);
            return YES;
        }
        NSLog(@"[YouTube/Плейлисты] %@ %@ %@: отказ от %@",
              videoId, save ? @"в" : @"из", target, client);
    }
    return NO;
}
+ (BOOL)setSubscribed:(BOOL)subscribed channel:(NSString *)channelId {
    if ([channelId length] == 0 || ![YTAuth isSignedIn]) {
        return NO;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:[NSArray arrayWithObject:channelId] forKey:@"channelIds"];
    [body setObject:(subscribed ? @"CgIIAxgA" : @"CgIIAxgB") forKey:@"params"];
    NSDictionary *json = [self post:(subscribed ? @"subscription/subscribe"
                                                : @"subscription/unsubscribe")
                               body:body
                             client:@"TVHTML5"
                          authorize:YES
                                ttl:0];
    NSLog(@"[YouTube/Канал] %@ на %@: %@", subscribed ? @"Подписка" : @"Отписка",
          channelId, json != nil ? @"удалась" : @"отказ");
    return json != nil;
}
+ (void)applySubscriptionEntitiesTo:(NSMutableDictionary *)result from:(id)json {
    NSArray *mutations = [YTJson arrayIn:
        [YTJson objectIn:[YTJson objectIn:json key:@"frameworkUpdates"]
                     key:@"entityBatchUpdate"] key:@"mutations"];
    NSDictionary *entity = nil;
    NSDictionary *bell = nil;
    for (NSDictionary *mutation in mutations) {
        NSDictionary *payload = [YTJson objectIn:mutation key:@"payload"];
        if (entity == nil) {
            entity = [YTJson objectIn:payload key:@"subscriptionStateEntity"];
        }
        if (bell == nil) {
            bell = [YTJson objectIn:payload key:@"subscriptionNotificationStateEntity"];
        }
    }
    if (entity == nil) {
        entity = [YTJson findFirst:@"subscriptionStateEntity" in:json limit:8000];
    }
    if (entity != nil) {
        [result setObject:[NSNumber numberWithBool:
            [YTJson boolIn:entity key:@"subscribed"]] forKey:@"subscribed"];
    }
    if (bell == nil) {
        bell = [YTJson findFirst:@"subscriptionNotificationStateEntity"
                              in:json limit:8000];
    }
    NSString *state = [[YTJson textIn:bell key:@"state"] uppercaseString];
    if ([state length] == 0) {
        return;
    }
    NSInteger picked = YTNotificationsUnknown;
    if ([state rangeOfString:@"ALL"].location != NSNotFound) {
        picked = YTNotificationsAll;
    } else if ([state rangeOfString:@"NONE"].location != NSNotFound ||
               [state rangeOfString:@"OFF"].location != NSNotFound) {
        picked = YTNotificationsNone;
    } else if ([state rangeOfString:@"DEFAULT"].location != NSNotFound ||
               [state rangeOfString:@"OCCASIONAL"].location != NSNotFound ||
               [state rangeOfString:@"PERSONALIZED"].location != NSNotFound) {
        picked = YTNotificationsPersonalized;
    }
    if (picked != YTNotificationsUnknown) {
        [result setObject:[NSNumber numberWithInteger:picked] forKey:@"notifications"];
    }
}
+ (NSInteger)notificationsIn:(NSDictionary *)subscribe {
    NSDictionary *toggle = [YTJson findFirst:@"subscriptionNotificationToggleButtonRenderer"
                                          in:subscribe limit:2000];
    if (toggle == nil) {
        return YTNotificationsUnknown;
    }
    NSString *current = [YTJson textIn:toggle key:@"currentStateId"];
    NSArray *states = [YTJson arrayIn:toggle key:@"states"];
    for (NSDictionary *node in states) {
        NSString *identifier = [YTJson stringIn:node key:@"stateId" fallback:nil];
        if (current != nil && ![identifier isEqualToString:current]) {
            continue;
        }
        NSString *icon = [YTJson textIn:[YTJson findFirst:@"icon" in:node limit:200]
                                    key:@"iconType"];
        NSString *label = [[YTJson renderedText:node key:@"state"] uppercaseString];
        if (label == nil) {
            label = [[YTJson renderedText:node key:@"tooltip"] uppercaseString];
        }
        NSString *mark = [icon length] > 0 ? [icon uppercaseString] : label;
        if (mark == nil) {
            continue;
        }
        if ([mark rangeOfString:@"OFF"].location != NSNotFound ||
            [mark rangeOfString:@"NONE"].location != NSNotFound ||
            [mark rangeOfString:@"ОТКЛ"].location != NSNotFound ||
            [mark rangeOfString:@"НЕТ"].location != NSNotFound) {
            return YTNotificationsNone;
        }
        if ([mark rangeOfString:@"ACTIVE"].location != NSNotFound ||
            [mark rangeOfString:@"ALL"].location != NSNotFound ||
            [mark rangeOfString:@"ВСЕ"].location != NSNotFound) {
            return YTNotificationsAll;
        }
        return YTNotificationsPersonalized;
    }
    return YTNotificationsUnknown;
}
static NSString *YTBase64(NSData *data) {
    static const char *alphabet =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const unsigned char *bytes = [data bytes];
    NSUInteger length = [data length];
    NSMutableString *text = [NSMutableString stringWithCapacity:(length + 2) / 3 * 4];
    for (NSUInteger i = 0; i < length; i += 3) {
        NSUInteger left = length - i;
        unsigned int block = (unsigned int)bytes[i] << 16;
        if (left > 1) { block |= (unsigned int)bytes[i + 1] << 8; }
        if (left > 2) { block |= (unsigned int)bytes[i + 2]; }
        [text appendFormat:@"%c%c", alphabet[(block >> 18) & 0x3F],
                                    alphabet[(block >> 12) & 0x3F]];
        [text appendFormat:@"%c", left > 1 ? alphabet[(block >> 6) & 0x3F] : '='];
        [text appendFormat:@"%c", left > 2 ? alphabet[block & 0x3F] : '='];
    }
    return text;
}
+ (NSString *)notificationParams:(NSInteger)state channel:(NSString *)channelId {
    NSData *identifier = [channelId dataUsingEncoding:NSUTF8StringEncoding];
    if ([identifier length] == 0 || [identifier length] > 127) {
        return nil;
    }
    unsigned char code = 1;
    if (state == YTNotificationsAll)  { code = 2; }
    if (state == YTNotificationsNone) { code = 3; }
    NSMutableData *blob = [NSMutableData data];
    unsigned char head[2] = {0x0A, (unsigned char)[identifier length]};
    [blob appendBytes:head length:2];
    [blob appendData:identifier];
    unsigned char tail[8] = {0x12, 0x02, 0x08, code, 0x18, 0x00, 0x20, 0x04};
    [blob appendBytes:tail length:8];
    return YTEncodeParameter(YTBase64(blob));
}
+ (BOOL)setNotifications:(NSInteger)state channel:(NSString *)channelId {
    if ([channelId length] == 0 || ![YTAuth isSignedIn]) {
        return NO;
    }
    NSString *params = [self notificationParams:state channel:channelId];
    if (params == nil) {
        return NO;
    }
    NSDictionary *json = [self post:@"notification/modify_channel_preference"
                               body:[NSDictionary dictionaryWithObject:params
                                                                forKey:@"params"]
                             client:@"TVHTML5"
                          authorize:YES
                                ttl:0];
    NSLog(@"[YouTube/Канал] Оповещения %ld для %@: %@",
          (long)state, channelId, json != nil ? @"приняты" : @"отказ");
    return json != nil;
}
+ (NSString *)playbackNonceForVideo:(NSString *)videoId {
    static NSString *const alphabet =
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    static NSString *nonce = nil;
    static NSString *owner = nil;
    @synchronized ([YTApi class]) {
        NSString *key = ([videoId length] > 0) ? videoId : @"";
        if (nonce == nil || ![owner isEqualToString:key]) {
            NSMutableString *fresh = [NSMutableString stringWithCapacity:16];
            for (NSUInteger i = 0; i < 16; i++) {
                [fresh appendFormat:@"%C",
                    [alphabet characterAtIndex:(arc4random() % 64)]];
            }
            nonce = [fresh copy];
            owner = [key copy];
        }
        return nonce;
    }
}
+ (NSString *)playbackNonce {
    return [self playbackNonceForVideo:YTStreamVideoId];
}
+ (void)pingStats:(NSString *)url {
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestReloadIgnoringLocalCacheData, 15.0);
    if (request == nil) {
        return;
    }
    NSString *token = [YTAuth accessToken];
    if ([token length] > 0) {
        [request setValue:[@"Bearer " stringByAppendingString:token]
       forHTTPHeaderField:@"Authorization"];
    }
    [request setValue:YTTvUserAgent forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"https://www.youtube.com/tv" forHTTPHeaderField:@"Referer"];
    NSString *datasync = [self activeAccountDatasync];
    if ([datasync length] > 0 && [token length] > 0) {
        [request setValue:datasync forHTTPHeaderField:@"X-YouTube-DataSync-Id"];
        NSRange bar = [datasync rangeOfString:@"||"];
        if (bar.location != NSNotFound && bar.location > 0 &&
            NSMaxRange(bar) < [datasync length]) {
            [request setValue:[datasync substringToIndex:bar.location]
           forHTTPHeaderField:@"X-Goog-PageId"];
        }
    }
    YTHttpResponse *answer = [YTHttp send:request bodyLimit:4096];
    NSLog(@"[YouTube/История] Сигнал %@: код %ld, канал %@%@",
          [[NSURL URLWithString:url] path], (long)[answer statusCode],
          [request valueForHTTPHeaderField:@"X-YouTube-DataSync-Id"] ?: @"по умолчанию",
          [request valueForHTTPHeaderField:@"X-Goog-PageId"] != nil ? @", профиль" : @"");
}
+ (void)reportWatched:(NSDictionary *)playerResponse
             position:(NSTimeInterval)position {
    [self reportWatched:playerResponse
               position:position
                   from:-1
                elapsed:0
                  final:NO];
}
+ (void)reportWatched:(NSDictionary *)playerResponse
             position:(NSTimeInterval)position
                 from:(NSTimeInterval)from
              elapsed:(NSTimeInterval)elapsed
                final:(BOOL)final {
    if (![YTAuth isSignedIn]) {
        return;
    }
    NSDictionary *tracking = [YTJson objectIn:playerResponse key:@"playbackTracking"];
    NSString *playback = [YTJson textIn:
        [YTJson objectIn:tracking key:@"videostatsPlaybackUrl"] key:@"baseUrl"];
    NSString *watchtime = [YTJson textIn:
        [YTJson objectIn:tracking key:@"videostatsWatchtimeUrl"] key:@"baseUrl"];
    if ([playback length] == 0 && [watchtime length] == 0) {
        NSLog(@"[YouTube/История] Адресов для сигналов нет — просмотр не отмечен");
        return;
    }
    NSTimeInterval length = [[YTJson textIn:
        [YTJson objectIn:playerResponse key:@"videoDetails"]
                   key:@"lengthSeconds"] doubleValue];
    NSString *videoId = [YTJson textIn:
        [YTJson objectIn:playerResponse key:@"videoDetails"] key:@"videoId"];
    NSString *common = [NSString stringWithFormat:
        @"&cpn=%@&ver=2&fs=0&volume=100&muted=0&state=playing"
        @"&c=TVHTML5&cver=%@&cplayer=UNIPLAYER&cmodel=SmartTV"
        @"&cos=Tizen&cosver=5.0&cplatform=TV&ctheme=CLASSIC&hl=%@&cr=%@",
        [self playbackNonce], [self clientVersion:@"TVHTML5"], [self hl], [self gl]];
    NSTimeInterval at = MAX(position, 0.0);
    BOOL opening = (from < 0);
    if (!final) {
        [self keepPendingWatch:videoId
                      playback:playback
                     watchtime:watchtime
                        length:length
                      reported:at
                        opened:!opening];
    }
    if (opening && [playback length] > 0) {
        [self pingStats:[NSString stringWithFormat:@"%@%@&cmt=%.3f",
            playback, common, at]];
    }
    if ([watchtime length] > 0) {
        NSTimeInterval begin = opening ? 0.0 : MAX(from, 0.0);
        NSTimeInterval end = MAX(at, begin);
        if (opening && end <= begin) {
            end = begin + 1.0;
        }
        NSTimeInterval spent = opening ? end : MAX(elapsed, 0.0);
        NSMutableString *url = [NSMutableString stringWithFormat:
            @"%@%@&cmt=%.3f&st=%.3f&et=%.3f&rt=%.3f",
            watchtime, common, at, begin, end, spent];
        if (length > 0) {
            [url appendFormat:@"&len=%.3f", length];
        }
        if (final) {
            [url appendString:@"&final=1"];
        }
        [self pingStats:url];
    }
    if (final) {
        [self forgetPendingWatch];
    } else if (opening) {
        [self markPendingWatchOpened:videoId];
    }
    NSLog(@"[YouTube/История] %@: отрезок %.0f…%.0f с, показ на %.0f с%@",
          videoId, opening ? 0.0 : MAX(from, 0.0), at, at,
          final ? @", запись закрыта" : @"");
}
#pragma mark Незакрытая запись просмотра
static NSString *const YTPendingWatchKey = @"YTPendingWatch";
static const NSTimeInterval YTPendingWatchLife = 6 * 3600;
+ (void)keepPendingWatch:(NSString *)videoId
                playback:(NSString *)playback
               watchtime:(NSString *)watchtime
                  length:(NSTimeInterval)length
                reported:(NSTimeInterval)reported
                  opened:(BOOL)opened {
    if ([videoId length] == 0 || [watchtime length] == 0) {
        return;
    }
    @synchronized ([YTApi class]) {
        NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
        NSDictionary *old = [settings dictionaryForKey:YTPendingWatchKey];
        BOOL wasOpened = [[old objectForKey:@"videoId"] isEqualToString:videoId]
                      && [[old objectForKey:@"opened"] boolValue];
        NSMutableDictionary *record = [NSMutableDictionary dictionary];
        [record setObject:videoId forKey:@"videoId"];
        [record setObject:watchtime forKey:@"watchtime"];
        if ([playback length] > 0) {
            [record setObject:playback forKey:@"playback"];
        }
        [record setObject:[NSNumber numberWithDouble:length] forKey:@"length"];
        [record setObject:[NSNumber numberWithDouble:reported] forKey:@"reported"];
        [record setObject:[NSNumber numberWithDouble:reported] forKey:@"position"];
        [record setObject:[NSNumber numberWithBool:(opened || wasOpened)] forKey:@"opened"];
        [record setObject:([self activeAccountDatasync] ?: @"") forKey:@"channel"];
        [record setObject:[NSNumber numberWithDouble:[NSDate timeIntervalSinceReferenceDate]]
                   forKey:@"savedAt"];
        [settings setObject:record forKey:YTPendingWatchKey];
        [settings synchronize];
    }
}
+ (void)markPendingWatchOpened:(NSString *)videoId {
    @synchronized ([YTApi class]) {
        NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *record =
            [[settings dictionaryForKey:YTPendingWatchKey] mutableCopy];
        if (![[record objectForKey:@"videoId"] isEqualToString:videoId]) {
            return;
        }
        [record setObject:[NSNumber numberWithBool:YES] forKey:@"opened"];
        [settings setObject:record forKey:YTPendingWatchKey];
        [settings synchronize];
    }
}
+ (void)forgetPendingWatch {
    @synchronized ([YTApi class]) {
        NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
        if ([settings objectForKey:YTPendingWatchKey] != nil) {
            [settings removeObjectForKey:YTPendingWatchKey];
            [settings synchronize];
        }
    }
}
+ (void)notePendingWatchPosition:(NSTimeInterval)position video:(NSString *)videoId {
    if (!(position > 0) || [videoId length] == 0) {
        return;
    }
    @synchronized ([YTApi class]) {
        NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *record =
            [[settings dictionaryForKey:YTPendingWatchKey] mutableCopy];
        if (![[record objectForKey:@"videoId"] isEqualToString:videoId]) {
            return;
        }
        [record setObject:[NSNumber numberWithDouble:position] forKey:@"position"];
        [settings setObject:record forKey:YTPendingWatchKey];
        [settings synchronize];
    }
}
+ (void)flushPendingWatch {
    NSDictionary *record;
    @synchronized ([YTApi class]) {
        record = [[NSUserDefaults standardUserDefaults] dictionaryForKey:YTPendingWatchKey];
    }
    if (record == nil) {
        return;
    }
    NSString *videoId = [record objectForKey:@"videoId"];
    NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate]
                       - [[record objectForKey:@"savedAt"] doubleValue];
    NSString *channel = [self activeAccountDatasync] ?: @"";
    BOOL signedIn = [YTAuth isSignedIn];
    BOOL fresh = (age >= 0 && age <= YTPendingWatchLife);
    BOOL sameChannel = [[record objectForKey:@"channel"] isEqualToString:channel];
    if (!signedIn || [videoId length] == 0 || !fresh || !sameChannel) {
        NSLog(@"[YouTube/История] Прерванную запись %@ не досылаем: %@", videoId,
              !signedIn ? @"вход не поднят"
                        : (!fresh ? @"слишком старая" : @"канал другой"));
        [self forgetPendingWatch];
        return;
    }
    NSTimeInterval position = MAX([[record objectForKey:@"position"] doubleValue], 1.0);
    NSTimeInterval reported = [[record objectForKey:@"reported"] doubleValue];
    NSTimeInterval length = [[record objectForKey:@"length"] doubleValue];
    BOOL opened = [[record objectForKey:@"opened"] boolValue];
    NSMutableDictionary *tracking = [NSMutableDictionary dictionary];
    [tracking setObject:[NSDictionary dictionaryWithObject:[record objectForKey:@"watchtime"]
                                                    forKey:@"baseUrl"]
                 forKey:@"videostatsWatchtimeUrl"];
    if ([[record objectForKey:@"playback"] length] > 0) {
        [tracking setObject:[NSDictionary dictionaryWithObject:[record objectForKey:@"playback"]
                                                        forKey:@"baseUrl"]
                     forKey:@"videostatsPlaybackUrl"];
    }
    NSDictionary *details = [NSDictionary dictionaryWithObjectsAndKeys:
        videoId, @"videoId",
        [NSString stringWithFormat:@"%.0f", length], @"lengthSeconds", nil];
    NSDictionary *json = [NSDictionary dictionaryWithObjectsAndKeys:
        tracking, @"playbackTracking", details, @"videoDetails", nil];
    NSLog(@"[YouTube/История] Досылаем запись, прерванную прошлым запуском: %@ до %.0f с%@",
          videoId, position, opened ? @"" : @", открытие не дошло");
    if (!opened) {
        [self reportWatched:json position:position from:-1 elapsed:0 final:NO];
        reported = position;
    }
    [self reportWatched:json
               position:position
                   from:reported
                elapsed:MAX(0.0, position - reported)
                  final:YES];
}
+ (NSDictionary *)playerResponse:(NSString *)videoId {
    if ([videoId length] == 0) {
        return nil;
    }
    @synchronized ([YTApi class]) {
        YTStreamVideoId = [videoId copy];
    }
    NSDictionary *primary = [self iosPlayerResponse:videoId];
    [self captureVisitorData:primary];
    if ([YTSettings delivery] == YTDeliverySabr &&
        ([YTAuth isSignedIn] || [YTWebAuth isSignedIn])) {
        NSDictionary *forced = [self fetchTvPlayer:videoId];
        if ([YTJson textIn:[YTJson objectIn:forced key:@"streamingData"]
                       key:@"serverAbrStreamingUrl"] != nil) {
            NSLog(@"[YouTube/Плеер] Подача SABR от TVHTML5 (%@)",
                  [self streamNote:forced]);
            [self captureVisitorData:forced];
            [self setStreamUserAgent:YTTvUserAgent binding:[self sessionBinding]];
            return forced;
        }
        if ([self isUpcomingBroadcast:forced]) {
            NSLog(@"[YouTube/Плеер] Эфир ещё не начался (%@) — ждём, "
                  @"остальных клиентов не спрашиваем",
                  [self playabilityReason:forced]);
            return forced;
        }
        NSLog(@"[YouTube/Плеер] TVHTML5 без подачи (%@) — идём за готовыми адресами",
              [self playabilityReason:forced]);
    }
    return [self androidVrPlayerResponse:videoId primary:primary];
}
+ (NSDictionary *)androidVrPlayerResponse:(NSString *)videoId {
    if ([videoId length] == 0) {
        return nil;
    }
    @synchronized ([YTApi class]) {
        YTStreamVideoId = [videoId copy];
    }
    NSDictionary *primary = [self iosPlayerResponse:videoId];
    [self captureVisitorData:primary];
    return [self androidVrPlayerResponse:videoId primary:primary];
}
+ (NSDictionary *)androidVrPlayerResponse:(NSString *)videoId
                                  primary:(NSDictionary *)primary {
    NSDictionary *vision = [self fetchVisionPlayer:videoId reloadToken:nil];
    if ([self playerHasStreams:vision]) {
        NSLog(@"[YouTube/Плеер] Потоки от VISIONOS (%@)", [self streamNote:vision]);
        [self captureVisitorData:vision];
        [self setStreamUserAgent:YTVisionUserAgent binding:nil];
        return vision;
    }
    NSLog(@"[YouTube/Плеер] VISIONOS без потоков (%@) — идём к ANDROID_VR",
          [self playabilityReason:vision]);
    NSDictionary *json = [self fetchAndroidVrPlayer:videoId];
    if ([self playerHasStreams:json]) {
        [self setStreamUserAgent:YTAndroidVrUserAgent binding:YTAndroidVrBinding];
        return json;
    }
    NSLog(@"[YouTube/Плеер] ANDROID_VR без потоков (%@); обновляем visitorData",
          [self playabilityReason:json]);
    [self invalidateVisitorData];
    NSDictionary *retry = [self fetchAndroidVrPlayer:videoId];
    if ([self playerHasStreams:retry]) {
        NSLog(@"[YouTube/Плеер] Повтор со свежим visitorData удался");
        [self setStreamUserAgent:YTAndroidVrUserAgent binding:YTAndroidVrBinding];
        return retry;
    }
    NSLog(@"[YouTube/Плеер] Повтор тоже без потоков (%@)", [self playabilityReason:retry]);
    NSDictionary *fallback = nil;
    NSString *fallbackAgent = nil;
    if ([YTAuth isSignedIn] || [YTWebAuth isSignedIn]) {
        NSDictionary *tv = [self fetchTvPlayer:videoId];
        [self captureVisitorData:tv];
        NSLog(@"[YouTube/Плеер] TVHTML5 с учётной записью: %@ (%@)",
              [self playabilityReason:tv], [self streamNote:tv]);
        if ([self playerHasAdaptiveStreams:tv]) {
            NSLog(@"[YouTube/Плеер] Потоки от TVHTML5");
            [self setStreamUserAgent:YTTvUserAgent binding:[self sessionBinding]];
            return tv;
        }
        if ([self playerHasStreams:tv]) {
            NSLog(@"[YouTube/Плеер] У TVHTML5 только склеенный поток — придержим");
            fallback = tv;
            fallbackAgent = YTTvUserAgent;
        }
        NSDictionary *legacy = [self fetchTvPlayer:videoId version:YTTvLegacyVersion];
        NSLog(@"[YouTube/Плеер] TVHTML5 версии %@: %@ (%@)", YTTvLegacyVersion,
              [self playabilityReason:legacy], [self streamNote:legacy]);
        if ([self playerHasAdaptiveStreams:legacy]) {
            NSLog(@"[YouTube/Плеер] Потоки от TVHTML5 старой версии");
            [self setStreamUserAgent:YTTvUserAgent binding:[self sessionBinding]];
            return legacy;
        }
        if (fallback == nil && [self playerHasStreams:legacy]) {
            fallback = legacy;
            fallbackAgent = YTTvUserAgent;
        }
    }
    if ([YTWebAuth isSignedIn]) {
        NSMutableDictionary *body = [NSMutableDictionary dictionary];
        [body setObject:videoId forKey:@"videoId"];
        [body setObject:[NSNumber numberWithBool:YES] forKey:@"contentCheckOk"];
        [body setObject:[NSNumber numberWithBool:YES] forKey:@"racyCheckOk"];
        [body setObject:[NSDictionary dictionaryWithObject:
            [NSDictionary dictionaryWithObject:@"HTML5_PREF_WANTS"
                                        forKey:@"html5Preference"]
                                                    forKey:@"contentPlaybackContext"]
                 forKey:@"playbackContext"];
        NSDictionary *web = [self post:@"player"
                                  body:body
                                client:@"WEB"
                             authorize:NO
                                   ttl:0];
        [self captureVisitorData:web];
        NSLog(@"[YouTube/Плеер] WEB с веб-сессией: %@ (%@)",
              [self playabilityReason:web], [self streamNote:web]);
        if ([self playerHasAdaptiveStreams:web]) {
            NSLog(@"[YouTube/Плеер] Потоки от WEB с веб-сессией");
            [self setStreamUserAgent:YTWebUserAgent binding:[self sessionBinding]];
            return web;
        }
        if ([self playerHasStreams:web]) {
            NSLog(@"[YouTube/Плеер] У WEB только склеенный поток — придержим");
            fallback = web;
            fallbackAgent = YTWebUserAgent;
        }
        NSDictionary *streaming = [YTJson objectIn:web key:@"streamingData"];
        if (streaming != nil) {
            NSLog(@"[YouTube/Плеер] WEB ответил без адресов (дорожек %lu, "
                  @"подача через SABR) — идём дальше",
                  (unsigned long)[[YTJson arrayIn:streaming key:@"adaptiveFormats"] count]);
        } else {
            NSLog(@"[YouTube/Плеер] WEB с веб-сессией без потоков (%@)",
                  [self playabilityReason:web]);
        }
    }
    NSLog(@"[YouTube/Плеер] IOS-клиент: %@ (%@)",
          [self playabilityReason:primary], [self streamNote:primary]);
    if ([self playerHasStreams:primary]) {
        NSLog(@"[YouTube/Плеер] Берём потоки у IOS-клиента");
        [self setStreamUserAgent:YTIosUserAgent binding:nil];
        return primary;
    }
    if ([YTAuth isSignedIn]) {
        NSDictionary *signedIn = [self iosPlayerResponse:videoId authorize:YES];
        NSLog(@"[YouTube/Плеер] IOS с учётной записью: %@ (%@)",
              [self playabilityReason:signedIn], [self streamNote:signedIn]);
        if ([self playerHasStreams:signedIn]) {
            NSLog(@"[YouTube/Плеер] Берём потоки у IOS с учётной записью");
            [self setStreamUserAgent:YTIosUserAgent binding:nil];
            return signedIn;
        }
    }
    if (fallback != nil) {
        NSLog(@"[YouTube/Плеер] Играем придержанный склеенный поток");
        [self setStreamUserAgent:fallbackAgent binding:[self sessionBinding]];
        return fallback;
    }
    if ([YTJson textIn:[YTJson objectIn:primary key:@"streamingData"]
                   key:@"hlsManifestUrl"] != nil) {
        NSLog(@"[YouTube/Плеер] Потоков нет, но есть готовый HLS от IOS-клиента");
        return primary;
    }
    return retry != nil ? retry : json;
}
+ (NSDictionary *)fetchTvPlayer:(NSString *)videoId {
    return [self fetchTvPlayer:videoId version:nil reloadToken:nil];
}
+ (NSDictionary *)fetchTvPlayer:(NSString *)videoId version:(NSString *)version {
    return [self fetchTvPlayer:videoId version:version reloadToken:nil];
}
+ (NSDictionary *)tvPlayerResponse:(NSString *)videoId reloadToken:(NSString *)token {
    if ([token length] == 0) {
        return nil;
    }
    return [self fetchTvPlayer:videoId version:nil reloadToken:token];
}
+ (NSDictionary *)refreshedPlayerResponse:(NSString *)videoId
                              reloadToken:(NSString *)token {
    if ([videoId length] == 0) {
        return nil;
    }
    if ([YTSettings delivery] == YTDeliverySabr &&
        ([YTAuth isSignedIn] || [YTWebAuth isSignedIn])) {
        NSDictionary *tv = [self fetchTvPlayer:videoId version:nil reloadToken:token];
        if ([YTJson textIn:[YTJson objectIn:tv key:@"streamingData"]
                       key:@"serverAbrStreamingUrl"] != nil) {
            return tv;
        }
        NSLog(@"[YouTube/Плеер] TVHTML5 обновиться не дал (%@) — спросим ANDROID_VR",
              [self playabilityReason:tv]);
    }
    return [self fetchAndroidVrPlayer:videoId reloadToken:token];
}
+ (NSDictionary *)fetchTvPlayer:(NSString *)videoId
                        version:(NSString *)version
                    reloadToken:(NSString *)token {
    YTVersionOverride = [version copy];
    NSMutableDictionary *context = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        @"HTML5_PREF_WANTS", @"html5Preference",
        nil];
    NSInteger sts = [YTPlayerJs signatureTimestamp];
    if (sts > 0) {
        [context setObject:[NSNumber numberWithInteger:sts] forKey:@"signatureTimestamp"];
    }
    NSMutableDictionary *playback = [NSMutableDictionary dictionaryWithObject:
        context forKey:@"contentPlaybackContext"];
    if ([token length] > 0) {
        [playback setObject:[NSDictionary dictionaryWithObject:
            [NSDictionary dictionaryWithObject:token forKey:@"token"]
                                                        forKey:@"reloadPlaybackParams"]
                     forKey:@"reloadPlaybackContext"];
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        videoId, @"videoId",
        [NSNumber numberWithBool:YES], @"contentCheckOk",
        [NSNumber numberWithBool:YES], @"racyCheckOk",
        playback, @"playbackContext",
        nil];
    [body setObject:[self playbackNonceForVideo:videoId] forKey:@"cpn"];
    NSString *poToken = [[YTPoToken shared] tokenFor:[self sessionBinding]];
    if ([poToken length] > 0) {
        [body setObject:[NSDictionary dictionaryWithObject:poToken forKey:@"poToken"]
                 forKey:@"serviceIntegrityDimensions"];
    }
    NSDictionary *json = [self post:@"player" body:body client:@"TVHTML5" authorize:YES ttl:0];
    YTVersionOverride = nil;
    return json;
}
+ (NSDictionary *)fetchAndroidVrPlayer:(NSString *)videoId {
    return [self fetchAndroidVrPlayer:videoId reloadToken:nil];
}
+ (NSDictionary *)fetchAndroidVrPlayer:(NSString *)videoId
                           reloadToken:(NSString *)token {
    NSString *visitorData = [self sessionVisitorData:videoId];
    NSMutableDictionary *client = [NSMutableDictionary dictionary];
    [client setObject:@"ANDROID_VR" forKey:@"clientName"];
    [client setObject:YTAndroidVrVersion forKey:@"clientVersion"];
    [client setObject:@"Oculus" forKey:@"deviceMake"];
    [client setObject:@"Quest 3" forKey:@"deviceModel"];
    [client setObject:[NSNumber numberWithInt:32] forKey:@"androidSdkVersion"];
    [client setObject:@"Android" forKey:@"osName"];
    [client setObject:@"12L" forKey:@"osVersion"];
    [client setObject:@"MOBILE" forKey:@"platform"];
    [client setObject:[self hl] forKey:@"hl"];
    [client setObject:[self gl] forKey:@"gl"];
    if ([visitorData length] > 0) {
        [client setObject:visitorData forKey:@"visitorData"];
    }
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObject:client forKey:@"client"], @"context",
        videoId, @"videoId",
        [NSNumber numberWithBool:YES], @"contentCheckOk",
        [NSNumber numberWithBool:YES], @"racyCheckOk",
        nil];
    if ([token length] > 0) {
        [payload setObject:[NSDictionary dictionaryWithObject:
            [NSDictionary dictionaryWithObject:
                [NSDictionary dictionaryWithObject:token forKey:@"token"]
                    forKey:@"reloadPlaybackParams"]
                forKey:@"reloadPlaybackContext"]
                    forKey:@"playbackContext"];
    }
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    [headers setObject:YTAndroidVrUserAgent forKey:@"User-Agent"];
    [headers setObject:@"28" forKey:@"X-YouTube-Client-Name"];
    [headers setObject:YTAndroidVrVersion forKey:@"X-YouTube-Client-Version"];
    if ([visitorData length] > 0) {
        [headers setObject:visitorData forKey:@"X-Goog-Visitor-Id"];
    }
    return [self postPlayerPayload:payload headers:headers];
}
+ (NSDictionary *)fetchVisionPlayer:(NSString *)videoId
                        reloadToken:(NSString *)token {
    NSString *visitorData = [self sessionVisitorData:videoId];
    NSMutableDictionary *client = [NSMutableDictionary dictionary];
    [client setObject:@"VISIONOS" forKey:@"clientName"];
    [client setObject:YTVisionVersion forKey:@"clientVersion"];
    [client setObject:@"Apple" forKey:@"deviceMake"];
    [client setObject:@"RealityDevice14,1" forKey:@"deviceModel"];
    [client setObject:@"visionOS" forKey:@"osName"];
    [client setObject:@"1.0.2.21O209" forKey:@"osVersion"];
    [client setObject:YTVisionUserAgent forKey:@"userAgent"];
    [client setObject:[self hl] forKey:@"hl"];
    [client setObject:[self gl] forKey:@"gl"];
    if ([visitorData length] > 0) {
        [client setObject:visitorData forKey:@"visitorData"];
    }
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObject:client forKey:@"client"], @"context",
        videoId, @"videoId",
        [NSNumber numberWithBool:YES], @"contentCheckOk",
        [NSNumber numberWithBool:YES], @"racyCheckOk",
        nil];
    if ([token length] > 0) {
        [payload setObject:[NSDictionary dictionaryWithObject:
            [NSDictionary dictionaryWithObject:
                [NSDictionary dictionaryWithObject:token forKey:@"token"]
                    forKey:@"reloadPlaybackParams"]
                forKey:@"reloadPlaybackContext"]
                    forKey:@"playbackContext"];
    }
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    [headers setObject:YTVisionUserAgent forKey:@"User-Agent"];
    [headers setObject:@"101" forKey:@"X-YouTube-Client-Name"];
    [headers setObject:YTVisionVersion forKey:@"X-YouTube-Client-Version"];
    if ([visitorData length] > 0) {
        [headers setObject:visitorData forKey:@"X-Goog-Visitor-Id"];
    }
    return [self postPlayerPayload:payload headers:headers];
}
+ (NSDictionary *)postPlayerPayload:(NSDictionary *)payload headers:(NSDictionary *)headers {
    NSMutableURLRequest *request =
        YTRequest(@"https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
                  NSURLRequestReloadIgnoringLocalCacheData, 25.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPMethod:@"POST"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:[self hl] forHTTPHeaderField:@"Accept-Language"];
    [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    [request setHTTPShouldHandleCookies:NO];
    for (NSString *name in headers) {
        [request setValue:[headers objectForKey:name] forHTTPHeaderField:name];
    }
    [request setHTTPBody:[YTJson encode:payload]];
    YTHttpResponse *response = [YTHttp send:request bodyLimit:4 * 1024 * 1024 caching:NO];
    if (![response isSuccessful]) {
        NSLog(@"[YouTube/Плеер] /player: код %ld, %@",
              (long)response.statusCode,
              [response.error localizedDescription] ?: @"без ошибки");
        return nil;
    }
    return [YTJson parse:response.body];
}
#pragma mark Shorts
+ (NSDictionary *)shortsAttempt:(NSString *)sequence
                         client:(NSString *)client
                      authorize:(BOOL)authorize {
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    NSString *endpoint;
    if ([sequence length] > 0) {
        endpoint = @"reel/reel_watch_sequence";
        [body setObject:sequence forKey:@"sequenceParams"];
    } else {
        endpoint = @"reel/reel_item_watch";
        [body setObject:@"REEL_WATCH_INPUT_TYPE_SEEDLESS" forKey:@"inputType"];
        [body setObject:@"CA8%3D" forKey:@"params"];
        [body setObject:[NSNumber numberWithBool:YES] forKey:@"disablePlayerResponse"];
    }
    return [self shortsPost:endpoint body:body client:client authorize:authorize];
}
+ (NSDictionary *)shortsPost:(NSString *)endpoint
                        body:(NSDictionary *)body
                      client:(NSString *)client
                   authorize:(BOOL)authorize {
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:body];
    NSMutableDictionary *context = [NSMutableDictionary dictionary];
    [context setObject:client forKey:@"clientName"];
    [context setObject:[self hl] forKey:@"hl"];
    [context setObject:[self gl] forKey:@"gl"];
    NSString *version;
    if ([client isEqualToString:@"TVHTML5"]) {
        version = YTTvPlayerVersion;
        [context setObject:@"TV" forKey:@"platform"];
        [context setObject:@"UNKNOWN_FORM_FACTOR" forKey:@"clientFormFactor"];
    } else if ([client isEqualToString:@"MWEB"]) {
        version = YTShortsMwebVersion;
        [context setObject:@"MOBILE" forKey:@"platform"];
    } else if ([client isEqualToString:@"ANDROID"]) {
        version = YTShortsAndroidVersion;
        [context setObject:[NSNumber numberWithInt:30] forKey:@"androidSdkVersion"];
    } else {
        version = YTShortsWebVersion;
    }
    [context setObject:version forKey:@"clientVersion"];
    NSMutableDictionary *whole =
        [NSMutableDictionary dictionaryWithObject:context forKey:@"client"];
    NSString *behalf = [self activeAccountPage];
    if ([behalf length] > 0) {
        [whole setObject:[NSDictionary dictionaryWithObject:behalf
                                                     forKey:@"onBehalfOfUser"]
                  forKey:@"user"];
    }
    [payload setObject:whole forKey:@"context"];
    NSString *url = [NSString stringWithFormat:
        @"https://www.youtube.com/youtubei/v1/%@?key=%@", endpoint, YTInnertubeKey];
    NSMutableURLRequest *request =
        YTRequest(url, NSURLRequestUseProtocolCachePolicy, 25.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPMethod:@"POST"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (authorize) {
        NSString *token = [YTAuth accessToken];
        if ([token length] > 0) {
            [request setValue:[@"Bearer " stringByAppendingString:token]
           forHTTPHeaderField:@"Authorization"];
        }
    }
    NSString *language = [NSString stringWithFormat:@"%@,%@;q=0.9", [self hl], [self hl]];
    [request setValue:language forHTTPHeaderField:@"Accept-Language"];
    [request setValue:version forHTTPHeaderField:@"X-YouTube-Client-Version"];
    if ([client isEqualToString:@"ANDROID"]) {
        [request setValue:@"3" forHTTPHeaderField:@"X-YouTube-Client-Name"];
        [request setValue:[NSString stringWithFormat:
            @"com.google.android.youtube/%@ (Linux; U; Android 11) gzip",
            YTShortsAndroidVersion]
       forHTTPHeaderField:@"User-Agent"];
    } else if ([client isEqualToString:@"TVHTML5"]) {
        [request setValue:@"7" forHTTPHeaderField:@"X-YouTube-Client-Name"];
        [request setValue:YTTvUserAgent forHTTPHeaderField:@"User-Agent"];
        [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
        [request setValue:@"https://www.youtube.com/tv" forHTTPHeaderField:@"Referer"];
    } else if ([client isEqualToString:@"MWEB"]) {
        [request setValue:@"2" forHTTPHeaderField:@"X-YouTube-Client-Name"];
        [request setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) "
                          @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 "
                          @"Mobile/15E148 Safari/604.1"
       forHTTPHeaderField:@"User-Agent"];
        [request setValue:YTFallbackVisitorData forHTTPHeaderField:@"X-Goog-Visitor-Id"];
        [request setValue:@"https://m.youtube.com" forHTTPHeaderField:@"Origin"];
        [request setValue:@"https://m.youtube.com/shorts/" forHTTPHeaderField:@"Referer"];
    } else {
        [request setValue:@"1" forHTTPHeaderField:@"X-YouTube-Client-Name"];
        [request setValue:YTWebUserAgent forHTTPHeaderField:@"User-Agent"];
        [request setValue:YTFallbackVisitorData forHTTPHeaderField:@"X-Goog-Visitor-Id"];
        [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
        [request setValue:@"https://www.youtube.com/shorts/" forHTTPHeaderField:@"Referer"];
    }
    [request setHTTPBody:[YTJson encode:payload]];
    NSLog(@"[YouTube/Shorts] → %@ (%@%@)", endpoint, client, authorize ? @", с токеном" : @"");
    YTHttpResponse *response = [YTHttp send:request bodyLimit:12 * 1024 * 1024];
    if (![response isSuccessful]) {
        NSLog(@"[YouTube/Shorts] %@ (%@): код %ld", endpoint, client,
              (long)response.statusCode);
        return nil;
    }
    return [YTJson parse:response.body];
}
+ (BOOL)shortsUsable:(NSDictionary *)json {
    if (json == nil) {
        return NO;
    }
    return [[YTJson findAll:@"reelWatchEndpoint" in:json limit:60000] count] > 0;
}
static NSString *YTShortsClient = nil;
static BOOL YTShortsAuthorized = NO;
+ (NSDictionary *)shorts:(NSString *)sequence {
    BOOL first = ([sequence length] == 0);
    if (first) {
        YTShortsClient = nil;
        YTShortsAuthorized = NO;
    }
    NSDictionary *json = nil;
    NSString *served = nil;
    BOOL servedAuth = NO;
    if (!first && YTShortsClient != nil) {
        json = [self shortsAttempt:sequence
                            client:YTShortsClient
                         authorize:YTShortsAuthorized];
        if ([self shortsUsable:json]) {
            served = YTShortsClient;
            servedAuth = YTShortsAuthorized;
        } else {
            json = nil;
        }
    }
    if (json == nil && [YTAuth isSignedIn]) {
        NSArray *clients = [NSArray arrayWithObjects:@"TVHTML5", @"MWEB", @"WEB", nil];
        for (NSString *client in clients) {
            NSDictionary *attempt = [self shortsAttempt:sequence
                                                 client:client
                                              authorize:YES];
            if ([self shortsUsable:attempt]) {
                json = attempt;
                served = client;
                servedAuth = YES;
                break;
            }
        }
    }
    if (json == nil && (first || ![YTAuth isSignedIn])) {
        NSDictionary *attempt = [self shortsAttempt:sequence
                                             client:@"WEB"
                                          authorize:NO];
        if ([self shortsUsable:attempt]) {
            json = attempt;
            served = @"WEB";
            servedAuth = NO;
            if ([YTAuth isSignedIn]) {
                NSLog(@"[YouTube/Shorts] Ни один клиент не принял токен — "
                      @"лента будет общей, не по учётной записи");
            }
        }
    }
    if (json == nil) {
        NSLog(@"[YouTube/Shorts] Продолжения не дал никто%@",
              (!first && [YTAuth isSignedIn])
                  ? @" — чужую ленту вместо своей не подставляем"
                  : @"");
        return nil;
    }
    YTShortsClient = served;
    YTShortsAuthorized = servedAuth;
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableSet *ads = [NSMutableSet set];
    NSArray *adSlots = [YTJson findAllOfAny:[NSArray arrayWithObjects:
                                                @"adSlotRenderer",
                                                @"adPlacementRenderer",
                                                @"instreamVideoAdRenderer",
                                                @"reelPlayerAdRenderer",
                                                @"adVideoRenderer",
                                                @"linearAdSequenceRenderer",
                                                @"displayAdRenderer",
                                                @"adBreakServiceRenderer", nil]
                                         in:json limit:60000];
    for (NSDictionary *slot in adSlots) {
        for (NSDictionary *inner in [YTJson findAll:@"reelWatchEndpoint"
                                                 in:slot limit:4000]) {
            NSString *adVideo = [YTJson textIn:inner key:@"videoId"];
            if ([adVideo length] == 11) {
                [ads addObject:adVideo];
            }
        }
    }
    if ([ads count] > 0) {
        NSLog(@"[YouTube/Shorts] Рекламных роликов в ответе: %lu — пропускаем",
              (unsigned long)[ads count]);
    }
    NSArray *endpoints = [YTJson findAll:@"reelWatchEndpoint" in:json limit:60000];
    for (NSDictionary *endpoint in endpoints) {
        NSString *videoId = [YTJson textIn:endpoint key:@"videoId"];
        if ([videoId length] != 11 || [seen containsObject:videoId]
            || [ads containsObject:videoId]) {
            continue;
        }
        if ([endpoint objectForKey:@"adClientParams"] != nil
            || [endpoint objectForKey:@"adsControlFlowOverrides"] != nil
            || [YTJson boolIn:endpoint key:@"isAd"]) {
            [ads addObject:videoId];
            continue;
        }
        [seen addObject:videoId];
        YTVideoItem *item = [[YTVideoItem alloc] init];
        item.videoId = videoId;
        item.title = @"Shorts";
        item.thumbnail = [NSString stringWithFormat:
            @"https://i.ytimg.com/vi/%@/hqdefault.jpg", videoId];
        NSDictionary *overlay = [YTJson findFirst:@"reelPlayerOverlayRenderer"
                                               in:endpoint limit:2000];
        NSString *title = [YTJson renderedText:overlay key:@"reelTitleText"];
        if ([title length] > 0) {
            item.title = title;
        }
        NSDictionary *header = [YTJson findFirst:@"reelPlayerHeaderRenderer"
                                              in:endpoint limit:2000];
        NSString *author = [YTJson renderedText:header key:@"channelTitleText"];
        if ([author length] > 0) {
            item.channelTitle = author;
        }
        item.channelThumbnail = [YTJson thumbnailIn:header
                                                key:@"channelThumbnail"
                                           minWidth:88];
        [items addObject:item];
    }
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    [result setObject:items forKey:@"items"];
    NSString *token = [YTJson textIn:json key:@"sequenceContinuation"];
    if (token == nil) {
        NSDictionary *command = [YTJson findFirst:@"continuationCommand" in:json limit:60000];
        token = [YTJson textIn:command key:@"token"];
    }
    if (token != nil) {
        [result setObject:token forKey:@"sequence"];
    }
    NSMutableString *listed = [NSMutableString string];
    for (YTVideoItem *entry in items) {
        [listed appendFormat:@"%@%@", [listed length] > 0 ? @", " : @"", entry.videoId];
    }
    NSLog(@"[YouTube/Shorts] В ленте по порядку: %@", listed);
    NSLog(@"[YouTube/Shorts] роликов: %lu, отдал %@ (%@), продолжение: %@",
          (unsigned long)[items count], served,
          servedAuth ? @"с токеном" : @"без токена",
          token != nil ? @"есть" : @"нет");
    return result;
}
#pragma mark Аккаунт
static NSString *const YTActivePageKey = @"YTActiveAccountPage";
static NSString *const YTActiveDatasyncKey = @"YTActiveAccountDatasync";
+ (NSString *)activeAccountPage {
    return [[NSUserDefaults standardUserDefaults] stringForKey:YTActivePageKey];
}
+ (NSString *)identityMark {
    if (![YTAuth isSignedIn]) {
        return @"гость";
    }
    NSString *page = [self activeAccountPage];
    return [page length] > 0 ? page : @"по умолчанию";
}
+ (NSString *)activeAccountDatasync {
    return [[NSUserDefaults standardUserDefaults] stringForKey:YTActiveDatasyncKey];
}
+ (void)setActiveAccountPage:(NSString *)page {
    [self setActiveAccountPage:page datasync:nil];
}
+ (void)setActiveAccountPage:(NSString *)page datasync:(NSString *)datasync {
    NSUserDefaults *settings = [NSUserDefaults standardUserDefaults];
    if ([page length] > 0) {
        [settings setObject:page forKey:YTActivePageKey];
    } else {
        [settings removeObjectForKey:YTActivePageKey];
    }
    if ([datasync length] > 0) {
        [settings setObject:datasync forKey:YTActiveDatasyncKey];
    } else {
        [settings removeObjectForKey:YTActiveDatasyncKey];
    }
    @synchronized ([YTApi class]) {
        YTUseDatasyncMark = NO;
    }
    [self forgetAccounts];
    [settings synchronize];
    [YTHttp dropMemoryCache];
    NSLog(@"[YouTube/Аккаунт] Выбран канал %@", [page length] > 0 ? page : @"по умолчанию");
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:YTAuthChangedNotification object:nil];
    });
}
+ (void)dumpAccountsResponse:(NSDictionary *)json tag:(NSString *)tag {
    static NSMutableSet *shown = nil;
    @synchronized ([YTApi class]) {
        if (shown == nil) { shown = [NSMutableSet set]; }
        if ([shown containsObject:tag]) { return; }
        [shown addObject:tag];
    }
    if (json == nil) {
        NSLog(@"[YouTube/Аккаунт] %@: ответа нет вовсе", tag);
        return;
    }
    NSArray *names = [NSArray arrayWithObjects:
        @"pageId", @"externalChannelId", @"datasyncId", @"identityToken",
        @"obfuscatedGaiaId", @"channelId", @"browseId", nil];
    for (NSString *name in names) {
        NSString *value = [YTJson findString:name in:json limit:200000];
        NSLog(@"[YouTube/Аккаунт] В ответе %@: %@", name,
              [value length] > 0 ? value : @"нет");
    }
    NSData *data = [YTJson encode:json];
    NSString *text = [[NSString alloc] initWithData:data
                                           encoding:NSUTF8StringEncoding];
    NSUInteger step = 700;
    NSLog(@"[YouTube/Аккаунт] Ответ %@ целиком, %lu знаков:", tag,
          (unsigned long)[text length]);
    for (NSUInteger at = 0; at < [text length]; at += step) {
        NSUInteger take = MIN(step, [text length] - at);
        NSLog(@"[YouTube/Аккаунт] %@ %lu| %@", tag, (unsigned long)(at / step),
              [text substringWithRange:NSMakeRange(at, take)]);
    }
}
+ (NSString *)pageIdIn:(NSDictionary *)item {
    NSString *page = [YTJson findString:@"pageId" in:item limit:20000];
    if ([page length] > 0) {
        return page;
    }
    page = [YTJson findString:@"personaId" in:item limit:20000];
    if ([page length] > 0) {
        return page;
    }
    return [YTJson findString:@"obfuscatedGaiaId" in:item limit:20000];
}
+ (NSString *)datasyncIdIn:(NSDictionary *)item {
    return [YTJson findString:@"datasyncIdToken" in:item limit:20000];
}
+ (NSArray *)accountsIn:(NSDictionary *)json {
    NSArray *items = [YTJson findAll:@"accountItem" in:json limit:4000];
    NSMutableArray *accounts = [NSMutableArray array];
    for (NSDictionary *item in items) {
        NSString *name = [YTJson renderedText:item key:@"accountName"];
        if ([name length] == 0) {
            continue;
        }
        NSMutableDictionary *account = [NSMutableDictionary dictionary];
        [account setObject:name forKey:@"name"];
        NSString *handle = [YTJson renderedText:item key:@"channelHandle"];
        if (handle == nil) { handle = [YTJson renderedText:item key:@"accountByline"]; }
        if (handle != nil) { [account setObject:handle forKey:@"handle"]; }
        NSString *avatar = [YTJson thumbnailIn:item key:@"accountPhoto" minWidth:88];
        if (avatar != nil) { [account setObject:avatar forKey:@"avatar"]; }
        NSString *page = [self pageIdIn:item];
        NSString *datasync = [self datasyncIdIn:item];
        if (datasync != nil) { [account setObject:datasync forKey:@"datasync"]; }
        if (page != nil) {
            [account setObject:page forKey:@"page"];
            NSLog(@"[YouTube/Аккаунт] «%@»: личность %@%@", name, page,
                  [datasync length] > 0 ? @", пара есть" : @"");
        } else {
            NSLog(@"[YouTube/Аккаунт] У канала «%@» метки владельца нет — "
                  @"переключиться на него не выйдет", name);
            [self dumpAccountsResponse:json tag:@"без метки"];
        }
        NSDictionary *browse = [YTJson findFirst:@"browseEndpoint" in:item limit:600];
        NSString *channelId = [YTJson textIn:browse key:@"browseId"];
        if ([channelId hasPrefix:@"UC"]) {
            [account setObject:channelId forKey:@"channelId"];
        }
        BOOL primary = ([YTJson objectIn:item key:@"accountByline"] != nil) ||
                       [YTJson boolIn:item key:@"isSelected"];
        [account setObject:[NSNumber numberWithBool:primary] forKey:@"primary"];
        [accounts addObject:account];
    }
    return accounts;
}
+ (NSDictionary *)accountReadMask {
    NSArray *wanted = [NSArray arrayWithObjects:
        @"returnOwner", @"returnBrandAccounts", @"returnPersonaAccounts",
        @"returnFamilyChildAccounts", nil];
    NSMutableDictionary *mask = [NSMutableDictionary dictionary];
    for (NSString *key in wanted) {
        [mask setObject:[NSNumber numberWithBool:YES] forKey:key];
    }
    [mask setObject:[NSNumber numberWithBool:NO]
             forKey:@"returnFamilyMembersAccounts"];
    return [NSDictionary dictionaryWithObject:mask forKey:@"accountReadMask"];
}
static NSArray *YTAccountsCache = nil;
static NSString *YTAccountsCacheFor = nil;
+ (void)forgetAccounts {
    @synchronized ([YTApi class]) {
        YTAccountsCache = nil;
        YTAccountsCacheFor = nil;
    }
}
+ (NSArray *)accountsList {
    if (![YTAuth isSignedIn]) {
        return [NSArray array];
    }
    @synchronized ([YTApi class]) {
        NSString *mark = [self identityMark];
        if (YTAccountsCache != nil && [YTAccountsCacheFor isEqualToString:mark]) {
            return YTAccountsCache;
        }
        NSDictionary *json = [self post:@"account/accounts_list"
                                   body:[self accountReadMask]
                                 client:@"TVHTML5"
                              authorize:YES
                                    ttl:900];
        NSArray *accounts = [self accountsIn:json];
        NSLog(@"[YouTube/Аккаунт] Каналов в записи: %lu",
              (unsigned long)[accounts count]);
        if ([accounts count] > 0) {
            YTAccountsCache = accounts;
            YTAccountsCacheFor = [mark copy];
        }
        return accounts;
    }
}
+ (NSDictionary *)currentAccount {
    NSArray *accounts = [self accountsList];
    if ([accounts count] == 0) {
        return nil;
    }
    NSString *chosen = [self activeAccountPage];
    if ([chosen length] > 0) {
        for (NSDictionary *account in accounts) {
            if ([[account objectForKey:@"page"] isEqualToString:chosen]) {
                return account;
            }
        }
    }
    for (NSDictionary *account in accounts) {
        if ([[account objectForKey:@"primary"] boolValue]) {
            return account;
        }
    }
    return [accounts objectAtIndex:0];
}
+ (NSString *)accountAvatarUrl {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    return [[self currentAccount] objectForKey:@"avatar"];
}
+ (NSDictionary *)accountProfile {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSDictionary *account = [self currentAccount];
    if (account == nil) {
        return nil;
    }
    return [NSDictionary dictionaryWithDictionary:account];
}
+ (NSArray *)subscriptions {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSDictionary *json = [self post:@"browse"
                               body:[NSDictionary dictionaryWithObject:@"FEchannels"
                                                                forKey:@"browseId"]
                             client:@"TVHTML5"
                          authorize:YES
                                ttl:900];
    if (json == nil) {
        return nil;
    }
    NSMutableArray *channels = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *found = [YTJson findAll:@"tileRenderer" in:json limit:200000];
    for (NSDictionary *tile in found) {
        NSString *contentType = [YTJson textIn:tile key:@"contentType"];
        if (![contentType isEqualToString:@"TILE_CONTENT_TYPE_CHANNEL"]) {
            continue;
        }
        NSString *channelId = [YTJson textIn:tile key:@"contentId"];
        if ([channelId length] == 0 || [seen containsObject:channelId]) {
            continue;
        }
        [seen addObject:channelId];
        NSDictionary *metadata = [YTJson objectIn:[YTJson objectIn:tile key:@"metadata"]
                                              key:@"tileMetadataRenderer"];
        NSString *title = [YTJson renderedText:metadata key:@"title"];
        NSDictionary *header = [YTJson objectIn:[YTJson objectIn:tile key:@"header"]
                                            key:@"tileHeaderRenderer"];
        NSString *thumbnail = [YTJson thumbnailIn:header key:@"thumbnail" minWidth:88];
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        [entry setObject:channelId forKey:@"channelId"];
        [entry setObject:(title ?: @"") forKey:@"title"];
        if (thumbnail != nil) { [entry setObject:thumbnail forKey:@"thumbnail"]; }
        [channels addObject:entry];
    }
    NSLog(@"[YouTube/Подписки] каналов найдено: %lu", (unsigned long)[channels count]);
    return channels;
}
+ (NSDictionary *)subscriptionsFeed:(NSString *)continuation {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:@"FEsubscriptions" forKey:@"browseId"];
    }
    return [self feedFrom:[self post:@"browse"
                                body:body
                              client:@"TVHTML5"
                           authorize:YES
                                 ttl:0]];
}
+ (NSDictionary *)history:(NSString *)continuation {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:@"FEhistory" forKey:@"browseId"];
    }
    return [self feedFrom:[self post:@"browse"
                                body:body
                              client:@"TVHTML5"
                           authorize:YES
                                 ttl:0]];
}
+ (NSString *)historyDayTitleIn:(NSDictionary *)node {
    NSString *title = [YTJson renderedText:node key:@"title"];
    if ([title length] == 0) {
        NSArray *headers = [NSArray arrayWithObjects:
            @"itemSectionHeaderRenderer", @"shelfHeaderRenderer",
            @"headerRenderer", @"richShelfHeaderRenderer", nil];
        for (NSString *name in headers) {
            NSDictionary *header = [YTJson findFirst:name in:node limit:400];
            title = [YTJson renderedText:header key:@"title"];
            if ([title length] > 0) {
                break;
            }
        }
    }
    if ([title length] == 0) {
        return nil;
    }
    NSArray *notDays = [NSArray arrayWithObjects:
        @"история", @"history", @"видео", @"videos", @"shorts",
        @"музыка", @"music", @"поиск", @"search", nil];
    NSString *lowered = [title lowercaseString];
    for (NSString *mark in notDays) {
        if ([lowered isEqualToString:mark]) {
            return nil;
        }
    }
    return title;
}
+ (NSDictionary *)historyPage:(NSString *)continuation {
    BOOL web = [YTWebAuth isSignedIn];
    if (!web && ![YTAuth isSignedIn]) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    if ([continuation length] > 0) {
        [body setObject:continuation forKey:@"continuation"];
    } else {
        [body setObject:@"FEhistory" forKey:@"browseId"];
    }
    NSDictionary *json = web
        ? [self post:@"browse" body:body client:@"WEB" authorize:NO ttl:0]
        : nil;
    if (json == nil) {
        json = [self post:@"browse" body:body client:@"TVHTML5" authorize:YES ttl:0];
    }
    if (json == nil) {
        return nil;
    }
    NSMutableDictionary *result =
        [NSMutableDictionary dictionaryWithDictionary:[self feedFrom:json]];
    NSMutableArray *groups = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *names = [NSArray arrayWithObjects:
        @"shelfRenderer", @"richShelfRenderer", @"itemSectionRenderer", nil];
    for (NSDictionary *hit in [YTJson findAllOfAny:names in:json limit:200000]) {
        NSDictionary *node = [hit objectForKey:@"node"];
        NSString *title = [self historyDayTitleIn:node];
        if ([title length] == 0) {
            continue;
        }
        NSMutableArray *items = [NSMutableArray array];
        for (YTVideoItem *item in [YTVideoItem parseFrom:node]) {
            NSString *key = [item.videoId length] > 0 ? item.videoId : item.title;
            if ([key length] == 0 || [seen containsObject:key]) {
                continue;
            }
            [seen addObject:key];
            [items addObject:item];
        }
        if ([items count] == 0) {
            continue;
        }
        NSMutableDictionary *group = [NSMutableDictionary dictionary];
        [group setObject:title forKey:@"title"];
        [group setObject:items forKey:@"items"];
        [groups addObject:group];
    }
    if ([groups count] == 0) {
        NSArray *items = [result objectForKey:@"items"];
        if ([items count] > 0) {
            [groups addObject:[NSDictionary dictionaryWithObject:items forKey:@"items"]];
        }
    }
    [result setObject:groups forKey:@"groups"];
    NSLog(@"[YouTube/История] дней %lu, роликов %lu, продолжение %@",
          (unsigned long)[groups count],
          (unsigned long)[[result objectForKey:@"items"] count],
          [result objectForKey:@"continuation"] != nil ? @"есть" : @"нет");
    return result;
}
+ (NSArray *)myPlaylists {
    if (![YTAuth isSignedIn]) {
        return nil;
    }
    NSDictionary *json = [self post:@"browse"
                               body:[NSDictionary dictionaryWithObject:@"FEplaylist_aggregation"
                                                                forKey:@"browseId"]
                             client:@"TVHTML5"
                          authorize:YES
                                ttl:900];
    return [self playlistsIn:json];
}
+ (NSArray *)playlistsIn:(id)json {
    if (json == nil) {
        return nil;
    }
    NSMutableArray *playlists = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *names = [NSArray arrayWithObjects:
        @"tileRenderer", @"playlistRenderer", @"gridPlaylistRenderer",
        @"lockupViewModel", nil];
    for (NSDictionary *hit in [YTJson findAllOfAny:names in:json limit:200000]) {
        NSDictionary *node = [hit objectForKey:@"node"];
        BOOL isTile = [[hit objectForKey:@"name"] isEqualToString:@"tileRenderer"];
        NSString *playlistId = isTile
            ? [YTJson textIn:node key:@"contentId"]
            : [YTJson textIn:node key:@"playlistId"];
        if (playlistId == nil) {
            playlistId = [YTJson textIn:node key:@"contentId"];
        }
        if ([playlistId hasPrefix:@"VL"]) {
            playlistId = [playlistId substringFromIndex:2];
        }
        NSString *contentType = [YTJson textIn:node key:@"contentType"];
        BOOL looksLikePlaylist = [playlistId hasPrefix:@"PL"]
            || [playlistId hasPrefix:@"RD"]
            || [playlistId hasPrefix:@"UL"]
            || [playlistId hasPrefix:@"OLA"]
            || [contentType rangeOfString:@"PLAYLIST"].location != NSNotFound;
        if ([playlistId length] == 0 || !looksLikePlaylist
            || [seen containsObject:playlistId]) {
            continue;
        }
        [seen addObject:playlistId];
        YTVideoItem *item = [[YTVideoItem alloc] init];
        item.playlistId = playlistId;
        if (isTile) {
            NSDictionary *metadata = [YTJson objectIn:[YTJson objectIn:node key:@"metadata"]
                                                  key:@"tileMetadataRenderer"];
            item.title = [YTJson renderedText:metadata key:@"title"];
            NSArray *lines = [YTJson arrayIn:metadata key:@"lines"];
            NSMutableArray *parts = [NSMutableArray array];
            for (NSDictionary *line in lines) {
                NSString *text = YTTileLineText(line, 0);
                if ([text length] > 0) {
                    [parts addObject:text];
                }
            }
            item.channelTitle = [parts componentsJoinedByString:@" • "];
            NSDictionary *header = [YTJson objectIn:[YTJson objectIn:node key:@"header"]
                                                key:@"tileHeaderRenderer"];
            NSDictionary *badge = [YTJson findFirst:@"thumbnailOverlayTimeStatusRenderer"
                                                 in:header limit:400];
            item.duration = [YTJson renderedText:badge key:@"text"];
            item.thumbnail = [YTJson thumbnailIn:header key:@"thumbnail" minWidth:480];
        } else {
            item.title = [YTJson renderedText:node key:@"title"];
            item.duration = [YTJson renderedText:node key:@"videoCountShortText"];
            if (item.duration == nil) {
                item.duration = [YTJson renderedText:node key:@"videoCountText"];
            }
            item.thumbnail = [YTJson thumbnailIn:node key:@"thumbnail" minWidth:480];
            if (item.thumbnail == nil) {
                NSDictionary *image = [YTJson findFirst:@"image" in:node limit:400];
                item.thumbnail = [YTJson thumbnailIn:image key:@"sources" minWidth:480];
            }
        }
        if ([item.title length] == 0) {
            item.title = YTLoc(@"Плейлист");
        }
        [playlists addObject:item];
    }
    NSLog(@"[YouTube/Плейлисты] подборок: %lu", (unsigned long)[playlists count]);
    return playlists;
}
#pragma mark Канал
+ (NSDictionary *)channel:(NSString *)channelId params:(NSString *)params {
    if ([channelId length] == 0) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:channelId forKey:@"browseId"];
    if ([params length] > 0) {
        [body setObject:params forKey:@"params"];
    }
    return [self channelFrom:body];
}
+ (NSDictionary *)channel:(NSString *)channelId tab:(NSString *)tab {
    if ([channelId length] == 0) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:channelId forKey:@"browseId"];
    if ([tab isEqualToString:@"videos"]) {
        [body setObject:@"EgZ2aWRlb3PyBgQKAjoA" forKey:@"params"];
    } else if ([tab isEqualToString:@"shorts"]) {
        [body setObject:@"EgZzaG9ydHPyBgUKA5oBAA%3D%3D" forKey:@"params"];
    } else if ([tab isEqualToString:@"playlists"]) {
        [body setObject:@"EglwbGF5bGlzdHPyBgQKAkIA" forKey:@"params"];
    } else if ([tab isEqualToString:@"featured"]) {
        [body setObject:@"EghmZWF0dXJlZPIGBAoCMgA%3D" forKey:@"params"];
    } else if ([tab isEqualToString:@"streams"]) {
        [body setObject:@"EgdzdHJlYW1z8gYECgJ6AA%3D%3D" forKey:@"params"];
    } else if ([tab isEqualToString:@"posts"]) {
        [body setObject:@"EgVwb3N0c_IGBAoCSgA%3D" forKey:@"params"];
    }
    return [self channelFrom:body];
}
+ (NSDictionary *)channelFrom:(NSDictionary *)body {
    BOOL signedIn = [YTWebAuth isSignedIn];
    NSDictionary *json = [self post:@"browse"
                               body:body
                             client:@"WEB"
                          authorize:NO
                                ttl:(signedIn ? 0 : YTFeedTTL)];
    if (json == nil) {
        return nil;
    }
    NSMutableDictionary *result =
        [NSMutableDictionary dictionaryWithDictionary:[self feedFrom:json]];
    NSDictionary *top = [YTJson objectIn:json key:@"header"];
    NSDictionary *header = [YTJson objectIn:top key:@"c4TabbedHeaderRenderer"];
    if (header == nil) {
        header = [YTJson objectIn:top key:@"pageHeaderRenderer"];
    }
    if (header == nil) {
        header = [YTJson findFirst:@"c4TabbedHeaderRenderer" in:json limit:4000];
    }
    if (header == nil) {
        header = [YTJson findFirst:@"pageHeaderRenderer" in:json limit:4000];
    }
    NSString *title = [YTJson renderedText:header key:@"title"];
    if (title == nil) { title = [YTJson textIn:header key:@"pageTitle"]; }
    if (title != nil) { [result setObject:title forKey:@"title"]; }
    NSString *handle = [YTJson renderedText:header key:@"channelHandleText"];
    if (handle != nil) { [result setObject:handle forKey:@"handle"]; }
    NSString *subscribers = [YTJson renderedText:header key:@"subscriberCountText"];
    if (subscribers != nil) { [result setObject:subscribers forKey:@"subscribers"]; }
    NSDictionary *metadata =
        [YTJson objectIn:[YTJson objectIn:json key:@"metadata"]
                     key:@"channelMetadataRenderer"];
    if (metadata == nil) {
        metadata = [YTJson findFirst:@"channelMetadataRenderer" in:json limit:4000];
    }
    NSString *avatar = [YTJson thumbnailIn:metadata key:@"avatar" minWidth:176];
    if (avatar == nil) {
        NSDictionary *decorated = [YTJson findFirst:@"decoratedAvatarViewModel"
                                                 in:json limit:8000];
        NSDictionary *inner = [YTJson findFirst:@"avatarViewModel"
                                             in:decorated limit:600];
        avatar = [YTJson thumbnailIn:[YTJson objectIn:inner key:@"image"]
                                 key:@"sources"
                            minWidth:176];
    }
    if (avatar == nil) {
        avatar = [self imageIn:json key:@"avatar" minWidth:176];
    }
    if (avatar != nil) { [result setObject:avatar forKey:@"avatar"]; }
    NSDictionary *pageHeader = [YTJson findFirst:@"pageHeaderViewModel" in:json limit:4000];
    NSDictionary *bannerNode = [YTJson objectIn:
        [YTJson objectIn:pageHeader key:@"banner"] key:@"imageBannerViewModel"];
    NSString *banner = [YTJson thumbnailIn:[YTJson objectIn:bannerNode key:@"image"]
                                       key:@"sources"
                                  minWidth:1024];
    if (banner == nil) {
        banner = [self imageIn:json key:@"banner" minWidth:1024];
    }
    if (banner != nil) { [result setObject:banner forKey:@"banner"]; }
    NSLog(@"[YouTube/Канал] Шапка: кружок %@, подложка %@",
          avatar != nil ? @"есть" : @"нет", banner != nil ? @"есть" : @"нет");
    NSString *description = [YTJson textIn:metadata key:@"description"];
    if (description != nil) { [result setObject:description forKey:@"description"]; }
    if ([result objectForKey:@"title"] == nil) {
        NSString *fromMetadata = [YTJson textIn:metadata key:@"title"];
        if (fromMetadata != nil) { [result setObject:fromMetadata forKey:@"title"]; }
    }
    if ([result objectForKey:@"handle"] == nil) {
        NSString *vanity = [YTJson textIn:metadata key:@"vanityChannelUrl"];
        NSRange mark = [vanity length] > 0
            ? [vanity rangeOfString:@"/@"]
            : NSMakeRange(NSNotFound, 0);
        if (mark.location != NSNotFound) {
            NSString *tail = [vanity substringFromIndex:NSMaxRange(mark)];
            tail = [tail stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding]
                 ?: tail;
            [result setObject:[@"@" stringByAppendingString:tail] forKey:@"handle"];
        }
    }
    if ([result objectForKey:@"subscribers"] == nil) {
        for (NSDictionary *row in
             [YTJson arrayIn:[YTJson findFirst:@"contentMetadataViewModel"
                                            in:pageHeader limit:2000]
                         key:@"metadataRows"]) {
            for (NSDictionary *part in [YTJson arrayIn:row key:@"metadataParts"]) {
                NSString *text = [YTJson textIn:[YTJson objectIn:part key:@"text"]
                                            key:@"content"];
                if ([text length] == 0) {
                    continue;
                }
                if ([text rangeOfString:@"одпис"].location != NSNotFound ||
                    [text rangeOfString:@"ubscrib"].location != NSNotFound) {
                    [result setObject:text forKey:@"subscribers"];
                } else if ([text hasPrefix:@"@"] && [result objectForKey:@"handle"] == nil) {
                    [result setObject:text forKey:@"handle"];
                }
            }
        }
    }
    NSMutableArray *sections = [NSMutableArray array];
    NSDictionary *columns =
        [YTJson objectIn:[YTJson objectIn:json key:@"contents"]
                     key:@"twoColumnBrowseResultsRenderer"];
    if (columns == nil) {
        columns = [YTJson findFirst:@"twoColumnBrowseResultsRenderer"
                                 in:json limit:4000];
    }
    for (NSDictionary *entry in [YTJson arrayIn:columns key:@"tabs"]) {
        NSDictionary *renderer = [YTJson objectIn:entry key:@"tabRenderer"];
        if (renderer == nil) {
            renderer = [YTJson objectIn:entry key:@"expandableTabRenderer"];
        }
        NSString *sectionTitle = [YTJson textIn:renderer key:@"title"];
        if ([sectionTitle length] == 0) {
            continue;
        }
        if ([sectionTitle isEqualToString:YTLoc(@"Поиск")] ||
            [sectionTitle isEqualToString:@"Search"]) {
            continue;
        }
        NSDictionary *endpoint = [YTJson objectIn:
            [YTJson objectIn:renderer key:@"endpoint"] key:@"browseEndpoint"];
        NSString *sectionParams = [YTJson textIn:endpoint key:@"params"];
        NSMutableDictionary *section = [NSMutableDictionary dictionary];
        [section setObject:sectionTitle forKey:@"title"];
        if ([sectionParams length] > 0) {
            [section setObject:sectionParams forKey:@"params"];
        }
        [sections addObject:section];
    }
    if ([sections count] > 0) {
        [result setObject:sections forKey:@"sections"];
    }
    [self applySubscriptionEntitiesTo:result from:json];
    if ([result objectForKey:@"subscribed"] == nil && [YTAuth isSignedIn]) {
        NSString *channelId = [body objectForKey:@"browseId"];
        NSDictionary *state = [self post:@"browse"
                                    body:[NSDictionary dictionaryWithObject:channelId
                                                                     forKey:@"browseId"]
                                  client:@"TVHTML5"
                               authorize:YES
                                     ttl:0];
        if (state != nil) {
            [self applySubscriptionEntitiesTo:result from:state];
            NSDictionary *button = [YTJson findFirst:@"subscribeButtonRenderer"
                                                  in:state limit:8000];
            if (button != nil && [result objectForKey:@"subscribed"] == nil) {
                [result setObject:[NSNumber numberWithBool:
                    [YTJson boolIn:button key:@"subscribed"]] forKey:@"subscribed"];
                NSInteger bell = [self notificationsIn:button];
                if (bell != YTNotificationsUnknown) {
                    [result setObject:[NSNumber numberWithInteger:bell]
                               forKey:@"notifications"];
                }
            }
        }
    }
    if ([result objectForKey:@"subscribed"] == nil) {
        NSDictionary *subscribe = [YTJson findFirst:@"subscribeButtonRenderer"
                                                 in:json limit:6000];
        if (subscribe != nil) {
            [result setObject:[NSNumber numberWithBool:
                [YTJson boolIn:subscribe key:@"subscribed"]] forKey:@"subscribed"];
            NSInteger bell = [self notificationsIn:subscribe];
            if (bell != YTNotificationsUnknown) {
                [result setObject:[NSNumber numberWithInteger:bell] forKey:@"notifications"];
            }
        }
    }
    NSLog(@"[YouTube/Канал] Разделов: %lu, подписка: %@",
          (unsigned long)[sections count],
          [result objectForKey:@"subscribed"] != nil
              ? ([[result objectForKey:@"subscribed"] boolValue] ? @"да" : @"нет")
              : @"сервер не сказал");
    return result;
}
+ (NSString *)imageIn:(id)tree key:(NSString *)key minWidth:(NSInteger)minWidth {
    NSDictionary *node = [YTJson findFirst:key in:tree limit:20000];
    if (node == nil) {
        return nil;
    }
    NSString *url = [YTJson thumbnailIn:node key:@"thumbnails" minWidth:minWidth];
    if (url == nil) {
        url = [YTJson thumbnailIn:node key:@"sources" minWidth:minWidth];
    }
    return url;
}
#pragma mark Подборка
+ (NSDictionary *)playlist:(NSString *)playlistId {
    NSString *identifier = playlistId;
    if ([identifier hasPrefix:@"VL"]) {
        identifier = [identifier substringFromIndex:2];
    }
    if ([identifier length] == 0) {
        return nil;
    }
    BOOL isMix = [identifier hasPrefix:@"RD"];
    NSString *browseId = isMix ? identifier
                               : [@"VL" stringByAppendingString:identifier];
    BOOL signedIn = [YTAuth isSignedIn];
    NSDictionary *json = [self post:@"browse"
                               body:[NSDictionary dictionaryWithObject:browseId
                                                                forKey:@"browseId"]
                             client:(signedIn ? @"TVHTML5" : @"WEB")
                          authorize:signedIn
                                ttl:YTFeedTTL];
    if (json == nil) {
        return nil;
    }
    NSMutableDictionary *result =
        [NSMutableDictionary dictionaryWithDictionary:[self feedFrom:json]];
    NSDictionary *header = [YTJson findFirst:@"playlistHeaderRenderer" in:json limit:6000];
    if (header == nil) {
        header = [YTJson findFirst:@"pageHeaderRenderer" in:json limit:6000];
    }
    NSString *title = [YTJson renderedText:header key:@"title"];
    if (title == nil) {
        NSDictionary *metadata = [YTJson findFirst:@"playlistMetadataRenderer" in:json limit:6000];
        title = [YTJson textIn:metadata key:@"title"];
    }
    if (title == nil) { title = [YTJson textIn:header key:@"pageTitle"]; }
    if (title != nil) { [result setObject:title forKey:@"title"]; }
    NSString *owner = [YTJson renderedText:header key:@"ownerText"];
    if (owner != nil) { [result setObject:owner forKey:@"channelTitle"]; }
    NSString *count = [YTJson renderedText:header key:@"numVideosText"];
    if (count == nil) { count = [YTJson renderedText:header key:@"videoCountText"]; }
    if (count != nil) { [result setObject:count forKey:@"subtitle"]; }
    NSString *thumbnail = [YTJson thumbnailIn:header key:@"playlistHeaderBanner" minWidth:480];
    if (thumbnail != nil) { [result setObject:thumbnail forKey:@"thumbnail"]; }
    return result;
}
+ (NSDictionary *)playlistContinuation:(NSString *)continuation {
    if ([continuation length] == 0) {
        return nil;
    }
    BOOL signedIn = [YTAuth isSignedIn];
    return [self feedFrom:[self post:@"browse"
                                body:[NSDictionary dictionaryWithObject:continuation
                                                                 forKey:@"continuation"]
                              client:(signedIn ? @"TVHTML5" : @"WEB")
                           authorize:signedIn
                                 ttl:0]];
}
+ (NSDictionary *)browseContinuation:(NSString *)continuation {
    if ([continuation length] == 0) {
        return nil;
    }
    return [self feedFrom:[self post:@"browse"
                                body:[NSDictionary dictionaryWithObject:continuation
                                                                 forKey:@"continuation"]
                              client:@"WEB"
                           authorize:NO
                                 ttl:0]];
}
@end
