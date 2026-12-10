#import "YTPoToken.h"
#import <UIKit/UIKit.h>
#import "YTHttp.h"
#import "YTJson.h"
#import "YTUtil.h"
#import "YTMemoryCensus.h"
static NSString *const YTBotguardRequestKey = @"O43z0dpjhgX20SCx4KAo";
static NSString *const YTBotguardApiKey = @"AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw";
static NSString *const YTStatusScheme = @"status://";
static NSString *const YTResponseScheme = @"botguard-response://";
@interface YTPoToken () <UIWebViewDelegate>
@end
@implementation YTPoToken {
    UIWebView *_web;
    NSString *_program;
    NSString *_globalName;
    NSString *_safeScript;
    NSString *_integrityToken;
    NSDate *_renewAfter;
    BOOL _started;
    BOOL _ready;
    NSString *_stage;
}
+ (YTPoToken *)shared {
    static YTPoToken *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[YTPoToken alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:shared
                                                 selector:@selector(memoryCensus:)
                                                     name:YTMemoryCensusNotification
                                                   object:nil];
    });
    return shared;
}
- (BOOL)isReady {
    @synchronized (self) {
        return _ready;
    }
}
- (void)memoryCensus:(NSNotification *)note {
    [[[note userInfo] objectForKey:YTMemoryCensusNotesKey] addObject:
        (_web != nil) ? ([self isReady] ? @"чеканщик PO поднят" : @"чеканщик PO поднимается")
                      : @"чеканщика PO нет"];
}
#pragma mark Шаг 1 — страница-решатель
- (void)prepare {
    @synchronized (self) {
        if (_started && (_renewAfter == nil || [_renewAfter timeIntervalSinceNow] > 0)) {
            return;
        }
        _started = YES;
        _ready = NO;
    }
    YTMain(^{ [self loadSolver]; });
}
- (void)loadSolver {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"challenge_solver"
                                                     ofType:@"html"];
    NSString *html = [NSString stringWithContentsOfFile:path
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    if ([html length] == 0) {
        NSLog(@"[YouTube/PO] Решатель не прочитался");
        return;
    }
    if (_web == nil) {
        _web = [[UIWebView alloc] initWithFrame:CGRectMake(-500, -500, 100, 100)];
        [_web setDelegate:self];
        [[[UIApplication sharedApplication] keyWindow] addSubview:_web];
    }
    NSLog(@"[YouTube/PO] Открываем решатель (%lu КБ)",
          (unsigned long)([html length] / 1024));
    _stage = @"страница открыта";
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(checkProgress)
                                               object:nil];
    [self performSelector:@selector(checkProgress) withObject:nil afterDelay:25.0];
    [_web loadHTMLString:html baseURL:[NSURL URLWithString:@"https://www.youtube.com"]];
}
- (void)checkProgress {
    if ([self isReady]) {
        return;
    }
    NSLog(@"[YouTube/PO] Чеканщик не поднялся за 25 с, дошли до «%@» — "
          @"попробуем заново при следующем ролике",
          [_stage length] > 0 ? _stage : @"начала");
    @synchronized (self) {
        _started = NO;
    }
}
#pragma mark Разговор со страницей
- (BOOL)webView:(UIWebView *)webView
    shouldStartLoadWithRequest:(NSURLRequest *)request
                navigationType:(UIWebViewNavigationType)navigationType {
    NSString *url = [[request URL] absoluteString];
    if ([url hasPrefix:YTStatusScheme]) {
        NSString *status = [url substringFromIndex:[YTStatusScheme length]];
        NSLog(@"[YouTube/PO] Решатель: %@", status);
        _stage = [status copy];
        if ([status isEqualToString:@"scriptsLoaded"]) {
            YTAsync(^{ [self requestChallenge]; });
        } else if ([status isEqualToString:@"vmReady"]) {
            [self askBotguard];
        } else if ([status isEqualToString:@"poReady"]) {
            @synchronized (self) { _ready = YES; }
            [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                     selector:@selector(checkProgress)
                                                       object:nil];
            NSLog(@"[YouTube/PO] Готово: чеканщик поднят");
        }
        return NO;
    }
    if ([url hasPrefix:YTResponseScheme]) {
        NSString *raw = [url substringFromIndex:[YTResponseScheme length]];
        NSString *answer = [raw stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
        NSLog(@"[YouTube/PO] Ответ программы: %lu знаков",
              (unsigned long)[answer length]);
        YTAsync(^{ [self requestIntegrityToken:answer]; });
        return NO;
    }
    return YES;
}
- (void)webView:(UIWebView *)webView didFailLoadWithError:(NSError *)error {
    NSLog(@"[YouTube/PO] Решатель не загрузился: %@", [error localizedDescription]);
}
#pragma mark Шаг 2 — задача от Google
- (NSDictionary *)askAttestation:(NSString *)method body:(NSDictionary *)body {
    NSString *address = [NSString stringWithFormat:
        @"https://www.youtube.com/api/jnn/v1/%@?noauth=1", method];
    NSMutableURLRequest *request =
        YTRequest(address, NSURLRequestReloadIgnoringLocalCacheData, 25.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPMethod:@"POST"];
    [request setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    [request setValue:YTBotguardApiKey forHTTPHeaderField:@"x-goog-api-key"];
    [request setValue:@"grpc-web-javascript/0.1" forHTTPHeaderField:@"x-user-agent"];
    [request setHTTPShouldHandleCookies:NO];
    [request setHTTPBody:[YTJson encode:body]];
    YTHttpResponse *response = nil;
    for (NSInteger attempt = 0; attempt < 3; attempt++) {
        response = [YTHttp send:request bodyLimit:4 * 1024 * 1024];
        if ([response isSuccessful]) {
            return [YTJson parse:response.body];
        }
        NSLog(@"[YouTube/PO] %@: код %ld%@", method, (long)response.statusCode,
              (attempt < 2) ? @" — пробуем снова" : @"");
        if (response.statusCode != 0) {
            return nil;
        }
        if (attempt < 2) {
            [NSThread sleepForTimeInterval:1.5];
        }
    }
    return nil;
}
- (void)requestChallenge {
    NSDictionary *json = [self askAttestation:@"Create"
                                         body:[NSDictionary dictionaryWithObject:YTBotguardRequestKey
                                                                          forKey:@"request_key"]];
    NSString *scrambled = nil;
    for (id value in [json allValues]) {
        if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 100) {
            scrambled = value;
            break;
        }
    }
    NSArray *parts = [self descramble:scrambled];
    if ([parts count] < 6) {
        NSLog(@"[YouTube/PO] Задача не разобралась — попробуем при следующем ролике");
        @synchronized (self) {
            _started = NO;
        }
        return;
    }
    id script = [parts objectAtIndex:1];
    if ([script isKindOfClass:[NSArray class]]) {
        for (id piece in script) {
            if ([piece isKindOfClass:[NSString class]] && [(NSString *)piece length] > 0) {
                script = piece;
                break;
            }
        }
    }
    @synchronized (self) {
        _safeScript = [script isKindOfClass:[NSString class]] ? [script copy] : nil;
        _program = [[parts objectAtIndex:4] copy];
        _globalName = [[parts objectAtIndex:5] copy];
    }
    if ([_safeScript length] == 0 || [_program length] == 0) {
        NSLog(@"[YouTube/PO] В задаче нет программы");
        return;
    }
    NSLog(@"[YouTube/PO] Задача получена: программа %lu знаков, исполнитель %lu КБ",
          (unsigned long)[_program length], (unsigned long)([_safeScript length] / 1024));
    _stage = @"задача получена";
    YTMain(^{ [self startProgram]; });
}
- (NSArray *)descramble:(NSString *)scrambled {
    if ([scrambled length] == 0) {
        return nil;
    }
    NSData *raw = [[NSData alloc] initWithBase64Encoding:scrambled];
    if ([raw length] == 0) {
        return nil;
    }
    NSMutableData *plain = [NSMutableData dataWithLength:[raw length]];
    const char *from = [raw bytes];
    char *to = [plain mutableBytes];
    for (NSUInteger i = 0; i < [raw length]; i++) {
        to[i] = from[i] + 97;
    }
    id json = [NSJSONSerialization JSONObjectWithData:plain options:0 error:NULL];
    return [json isKindOfClass:[NSArray class]] ? json : nil;
}
#pragma mark Шаг 3 — запуск программы
- (void)startProgram {
    NSString *script = nil;
    NSString *program = nil;
    NSString *globalName = nil;
    @synchronized (self) {
        script = _safeScript;
        program = _program;
        globalName = _globalName;
        _safeScript = nil;
        _program = nil;
    }
    [_web stringByEvaluatingJavaScriptFromString:script];
    NSString *run = [NSString stringWithFormat:
        @"(function(){try{runBotguardChallenge(\"%@\",\"%@\");return 'запущено';}"
        @"catch(e){return 'ошибка: '+e;}})()", program, globalName];
    NSString *result = [_web stringByEvaluatingJavaScriptFromString:run];
    NSLog(@"[YouTube/PO] Программа: %@", result ?: @"ответа нет");
}
- (void)askBotguard {
    NSString *result = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){try{createPOSignalOutput();return 'спрошено';}"
        @"catch(e){return 'ошибка: '+e;}})()"];
    NSLog(@"[YouTube/PO] Ответ у программы: %@", result ?: @"ответа нет");
}
#pragma mark Шаг 4 — токен целостности
- (void)requestIntegrityToken:(NSString *)botguardResponse {
    NSDictionary *json = [self askAttestation:@"GenerateIT"
                                         body:[NSDictionary dictionaryWithObjectsAndKeys:
                                                  YTBotguardRequestKey, @"request_key",
                                                  botguardResponse, @"botguard_response",
                                                  nil]];
    NSString *token = [YTJson textIn:json key:@"integrityToken"];
    if ([token length] == 0) {
        NSLog(@"[YouTube/PO] Токена целостности не выдали");
        return;
    }
    NSInteger ttl = [YTJson intIn:json key:@"estimatedTtlSecs" fallback:3600];
    @synchronized (self) {
        _integrityToken = [token copy];
        _renewAfter = [NSDate dateWithTimeIntervalSinceNow:ttl * 0.8];
    }
    NSLog(@"[YouTube/PO] Токен целостности получен, годен %ld с", (long)ttl);
    _stage = @"токен целостности получен";
    YTMain(^{
        NSString *start = [NSString stringWithFormat:
            @"(function(){try{processIntegrityToken(\"%@\");return 'поднимаем';}"
            @"catch(e){return 'ошибка: '+e;}})()", token];
        NSLog(@"[YouTube/PO] Чеканщик: %@",
              [_web stringByEvaluatingJavaScriptFromString:start] ?: @"ответа нет");
    });
}
#pragma mark Шаг 5 — чеканка
- (NSString *)tokenFor:(NSString *)binding {
    if (![self isReady] || [binding length] == 0) {
        return nil;
    }
    __block NSString *token = nil;
    dispatch_block_t mint = ^{
        token = [_web stringByEvaluatingJavaScriptFromString:
            [NSString stringWithFormat:
                @"(function(){try{return mintPOToken(\"%@\")||'';}"
                @"catch(e){return '';}})()", binding]];
    };
    if ([NSThread isMainThread]) {
        mint();
    } else {
        dispatch_sync(dispatch_get_main_queue(), mint);
    }
    if ([token length] == 0) {
        NSLog(@"[YouTube/PO] Токен не отчеканился для %@", binding);
        return nil;
    }
    return token;
}
@end
