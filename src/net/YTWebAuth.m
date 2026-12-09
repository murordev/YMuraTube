#import "YTWebAuth.h"

#import <CommonCrypto/CommonDigest.h>

#import "YTHttp.h"

NSString *const YTWebAuthChangedNotification = @"YTWebAuthChanged";

/** Под каким именем лежит отложенная веб-сессия. */
static NSString *const YTWebSessionKey = @"YTWebSessionCookies";

/** Пробовали ли уже добирать `LOGIN_INFO` в этом запуске. */
static BOOL YTFetchingLoginInfo = NO;
static NSTimeInterval YTLastLoginInfoTry = 0;
static NSInteger YTLoginInfoTries = 0;

/**
 * Хранилище берётся по имени в рантайме.
 *
 * `NSHTTPCookieStorage` — из той же семьи NSURL*, что и `NSURLRequest`:
 * в SDK 9.3 он числится за CFNetwork, а на iOS 7 живёт в Foundation.
 * Прямая ссылка на класс привязала бы нас к CFNetwork, и приложение
 * не запустилось бы на семёрке — эту ошибку уже ловили однажды,
 * теперь её сторожит `check-macho.py`.
 */
static id YTCookieStorage(void) {
    return [YTNetworkClass(@"NSHTTPCookieStorage") sharedHTTPCookieStorage];
}

/**
 * Имена куки, по которым узнаётся вход, — в том же порядке, что
 * в `BuildSapisidAuthorization` оригинала. Первая найденная и идёт
 * в подпись.
 */
static NSArray *YTSapisidNames(void) {
    static NSArray *names = nil;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        names = [[NSArray alloc] initWithObjects:
            @"SAPISID", @"__Secure-3PAPISID", @"__Secure-1PAPISID", nil];
    });

    return names;
}

@implementation YTWebAuth

/**
 * Куки берутся из общего хранилища — того же, куда их кладёт UIWebView
 * при входе и откуда их берёт NSURLConnection в наших запросах.
 */
+ (NSString *)sapisid {
    id storage = YTCookieStorage();

    NSArray *cookies = [storage cookies];

    /**
     * Кука берётся строго с домена youtube.com.
     *
     * Google кладёт одноимённые `SAPISID` и на `google.com`, и на
     * `youtube.com`, и значения у них разные. Запрос уходит на
     * music.youtube.com, то есть с собой несёт только куку youtube.com.
     * Подпись от куки google.com к нему не подходит: сервер не найдёт
     * пару «подпись + кука» и ответит как гостю — а приложение при этом
     * будет считать себя вошедшим. Именно на этом и спотыкался вход
     * на iOS 13: куки собирались с accounts.google.com, домен youtube.com
     * не получал ничего, и вся библиотека приходила гостевой.
     */
    for (NSString *name in YTSapisidNames()) {
        for (NSHTTPCookie *cookie in cookies) {
            if (![[cookie name] isEqualToString:name] || [[cookie value] length] == 0) {
                continue;
            }

            if ([[[cookie domain] lowercaseString] rangeOfString:@"youtube.com"].location
                != NSNotFound) {
                return [cookie value];
            }
        }
    }

    return nil;
}

+ (BOOL)isSignedIn {
    return [[self sapisid] length] > 0;
}

/**
 * Рассылает уведомление только при смене состояния входа.
 *
 * `keepLoginInfo` зовётся сторожем каждые две секунды, пока открыто окно
 * входа, и без этой проверки каждый вызов перезагружал бы ленты.
 */
+ (void)postAuthIfChanged {
    static BOOL known = NO;
    static BOOL wasSignedIn = NO;

    BOOL signedIn = [self isSignedIn];

    if (known && signedIn == wasSignedIn) {
        return;
    }

    known = YES;
    wasSignedIn = signedIn;

    [[NSNotificationCenter defaultCenter] postNotificationName:YTWebAuthChangedNotification
                                                        object:nil];
}

+ (NSString *)authorizationForOrigin:(NSString *)origin {
    NSString *sapisid = [self sapisid];

    if ([sapisid length] == 0) {
        return nil;
    }

    long long seconds = (long long)[[NSDate date] timeIntervalSince1970];

    NSString *source = [NSString stringWithFormat:@"%lld %@ %@",
                        seconds, sapisid, origin];

    /**
     * SHA-1 из CommonCrypto: он есть с самых первых версий системы,
     * и тащить ради одного отпечатка что-то ещё незачем.
     */
    NSData *raw = [source dataUsingEncoding:NSUTF8StringEncoding];

    unsigned char digest[CC_SHA1_DIGEST_LENGTH];

    CC_SHA1([raw bytes], (CC_LONG)[raw length], digest);

    NSMutableString *hex = [NSMutableString string];

    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }

    return [NSString stringWithFormat:@"SAPISIDHASH %lld_%@", seconds, hex];
}

+ (NSString *)loginUrl {
    /**
     * Адрес — из `LoginWebViewPage`, только возврат ведёт не в музыку,
     * а на youtube.com: сессия одна на оба, но по адресу возврата
     * удобнее понять, что вход закончился.
     */
    return @"https://accounts.google.com/ServiceLogin?service=youtube"
           @"&continue=https%3A%2F%2Fwww.youtube.com%2F";
}

+ (void)signOut {
    id storage = YTCookieStorage();

    for (NSHTTPCookie *cookie in [[storage cookies] copy]) {
        NSString *domain = [cookie domain];

        if ([domain rangeOfString:@"youtube.com"].location != NSNotFound
            || [domain rangeOfString:@"google.com"].location != NSNotFound) {

            [storage deleteCookie:cookie];
        }
    }

    [[NSUserDefaults standardUserDefaults] removeObjectForKey:YTWebSessionKey];
    [[NSUserDefaults standardUserDefaults] synchronize];

    [[NSNotificationCenter defaultCenter] postNotificationName:YTWebAuthChangedNotification
                                                        object:nil];
}

/**
 * Имена кук, по которым Google узнаёт вошедшего.
 *
 * `SAPISID` и её собратья идут в подпись, `SID` с `HSID` и `SSID` —
 * сам сеанс, `LOGIN_INFO` — то, чем YouTube отличает вошедшего от гостя.
 * Не хватает хоть одной существенной — и сервер встречает нас проверкой
 * «вы не бот», хотя вход как будто состоялся.
 */
static NSArray *YTSessionNames(void) {
    static NSArray *names = nil;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        names = [[NSArray alloc] initWithObjects:
            @"SID", @"HSID", @"SSID", @"APISID", @"SAPISID",
            @"__Secure-1PSID", @"__Secure-3PSID",
            @"__Secure-1PAPISID", @"__Secure-3PAPISID",
            @"LOGIN_INFO", nil];
    });

    return names;
}

+ (NSString *)sessionReport {
    id storage = YTCookieStorage();

    NSMutableSet *have = [NSMutableSet set];

    /**
     * Считаем только куки домена youtube.com: именно они уйдут с запросом
     * к music.youtube.com. Куки google.com в общем хранилище тоже есть,
     * но к нашим запросам они отношения не имеют и не должны выдавать
     * неполный сеанс за полный.
     */
    for (NSHTTPCookie *cookie in [storage cookies]) {
        NSString *domain = [cookie domain];

        if ([domain rangeOfString:@"youtube.com"].location == NSNotFound) {
            continue;
        }

        [have addObject:[cookie name]];
    }

    NSMutableArray *missing = [NSMutableArray array];

    for (NSString *name in YTSessionNames()) {
        if (![have containsObject:name]) {
            [missing addObject:name];
        }
    }

    if ([missing count] == 0) {
        return @"все нужные куки на месте";
    }

    NSString *report = [NSString stringWithFormat:@"не хватает: %@",
            [missing componentsJoinedByString:@", "]];
    return report;
}

/**
 * Где какие куки сеанса лежат.
 *
 * `SAPISID` на `google.com` и на `youtube.com` — разные значения, и подпись
 * обязана совпасть с той кукой, что уйдёт в запросе. Поэтому в журнале
 * видно не только имя, но и домен.
 */
+ (NSString *)sessionDomains {
    id storage = YTCookieStorage();

    NSMutableArray *out = [NSMutableArray array];

    for (NSHTTPCookie *cookie in [storage cookies]) {
        NSString *name = [cookie name];

        if (![YTSessionNames() containsObject:name]) {
            continue;
        }

        NSString *domain = [cookie domain];

        if ([domain rangeOfString:@"youtube.com"].location == NSNotFound &&
            [domain rangeOfString:@"google.com"].location == NSNotFound) {
            continue;
        }

        if ([out count] < 24) {
            [out addObject:[NSString stringWithFormat:@"%@@%@", name, domain]];
        }
    }

    return [out componentsJoinedByString:@", "];
}

#pragma mark Запас на следующий запуск

+ (void)keepSession {
    id storage = YTCookieStorage();

    NSMutableArray *kept = [NSMutableArray array];

    for (NSHTTPCookie *cookie in [storage cookies]) {
        NSString *domain = [cookie domain];

        if ([domain rangeOfString:@"youtube.com"].location == NSNotFound
            && [domain rangeOfString:@"google.com"].location == NSNotFound) {
            continue;
        }

        /**
         * Куку откладываем её же описанием: словарь свойств переживает
         * запись в настройки, а сам объект — нет.
         */
        NSDictionary *properties = [cookie properties];

        if (properties != nil) {
            [kept addObject:properties];
        }
    }

    if ([kept count] == 0) {
        return;
    }

    [[NSUserDefaults standardUserDefaults] setObject:kept forKey:YTWebSessionKey];
    [[NSUserDefaults standardUserDefaults] synchronize];

    /**
     * Пишем в журнал только при изменении набора: сторож окна входа
     * зовёт `keepSession` каждые две секунды, и одинаковые строки
     * вытеснили бы из журнала всё остальное.
     */
    static NSUInteger lastCount = 0;
    static NSString *lastReport = nil;

    NSString *report = [self sessionReport];

    if ([kept count] != lastCount || ![report isEqualToString:lastReport]) {
        lastCount = [kept count];
        lastReport = [report copy];

        NSLog(@"[YouTube/Вход] Веб-сессия отложена: кук %lu, %@",
              (unsigned long)[kept count], report);
        NSLog(@"[YouTube/Вход] Куки по доменам: %@", [self sessionDomains]);
    }

    [self postAuthIfChanged];

    // LOGIN_INFO выставляет сам YouTube, а мы туда не ходим, — добираем.
    [self completeLoginInfo];
}

+ (void)restoreSession {
    // Уже есть — значит, хранилище донесло само, и мешать ему незачем.
    if ([self isSignedIn]) {
        return;
    }

    NSArray *kept = [[NSUserDefaults standardUserDefaults] objectForKey:YTWebSessionKey];

    if ([kept count] == 0) {
        return;
    }

    id storage = YTCookieStorage();
    NSUInteger back = 0;

    for (NSDictionary *properties in kept) {
        // Класс по имени — прямая ссылка тянет CFNetwork, см. `YTCookieStorage`.
        NSHTTPCookie *cookie =
            [YTNetworkClass(@"NSHTTPCookie") cookieWithProperties:properties];

        if (cookie != nil) {
            [storage setCookie:cookie];

            back++;
        }
    }

    NSLog(@"[YouTube/Вход] Веб-сессия поднята из запаса: кук %lu, вход %@, %@",
          (unsigned long)back, [self isSignedIn] ? @"есть" : @"не собрался",
          [self sessionReport]);

    if ([self isSignedIn]) {
        [self postAuthIfChanged];
    }
}

+ (void)completeLoginInfo {
    if (YTFetchingLoginInfo || ![self isSignedIn]) {
        return;
    }

    if ([[self sessionReport] rangeOfString:@"LOGIN_INFO"].location == NSNotFound) {
        return;
    }

    /**
     * Попытки ограничены и разведены по времени.
     *
     * `keepSession` зовётся каждые две секунды, пока открыто окно входа.
     * Без этого ограничения недостающая кука порождала бы по запросу
     * на youtube.com каждые две секунды. И попыток несколько, а не одна:
     * сессия собирается частями, и первый заход может случиться раньше,
     * чем Google поставит всё нужное.
     */
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    if (YTLoginInfoTries >= 3 || now - YTLastLoginInfoTry < 25.0) {
        return;
    }

    YTLoginInfoTries++;
    YTLastLoginInfoTry = now;
    YTFetchingLoginInfo = YES;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        /**
         * Обычный заход на youtube.com с уже полученными куками: ответ
         * выставляет `LOGIN_INFO`, а её кладёт в общее хранилище сам
         * NSURLConnection.
         */
        NSMutableURLRequest *request =
            [YTNetworkClass(@"NSMutableURLRequest") requestWithURL:
                [NSURL URLWithString:@"https://www.youtube.com/"]];

        [request setHTTPShouldHandleCookies:YES];
        [request setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 12_5_7 like Mac OS X) "
                          @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 "
                          @"Mobile/15E148 Safari/604.1"
        forHTTPHeaderField:@"User-Agent"];

        YTHttpResponse *response = [YTHttp send:request bodyLimit:(2 * 1024 * 1024)];

        BOOL nowSigned = [self isSignedIn];

        NSLog(@"[YouTube/Вход] Добираем LOGIN_INFO: HTTP %ld, вход %@, %@",
              (long)response.statusCode, nowSigned ? @"есть" : @"нет",
              [self sessionReport]);

        dispatch_async(dispatch_get_main_queue(), ^{
            YTFetchingLoginInfo = NO;

            [self keepSession];

            [self postAuthIfChanged];
        });
    });
}

@end
