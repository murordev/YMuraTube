#import "YTSimpleScreens.h"
#import "YTStrings.h"
#import "YTHttp.h"
#import "YTWebAuth.h"
#import "YTMetrics.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTUtil.h"
static NSString *const YTChallengeUserAgent =
    @"Mozilla/5.0 (iPhone; CPU iPhone OS 12_5_7 like Mac OS X) "
    @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1";
static NSString *const YTLoginUserAgent =
    @"Opera/9.80 (J2ME/MIDP; Opera Mini/5.0 (SymbianOS/24.838; U; en) "
    @"Presto/2.5.25 Version/10.54";
static void YTUseUserAgent(NSString *agent) {
    [[NSUserDefaults standardUserDefaults] registerDefaults:
        [NSDictionary dictionaryWithObject:agent forKey:@"UserAgent"]];
    [[NSUserDefaults standardUserDefaults] setObject:agent forKey:@"UserAgent"];
}
@interface YTChallengeViewController () <UIWebViewDelegate>
@end
@implementation YTChallengeViewController {
    NSString *_videoId;
    dispatch_block_t _onDone;
    UIView *_bar;
    UIButton *_close;
    UILabel *_barTitle;
    UIButton *_done;
    UIWebView *_web;
    UIView *_modern;
    NSTimer *_watch;
    NSUInteger _movedCookies;
    YTLoadingRing *_busy;
    UILabel *_hint;
    NSString *_returnAction;
    NSString *_returnFields;
    BOOL _fallbackTried;
    BOOL _tokenSent;
    BOOL _login;
}
- (id)initWithVideoId:(NSString *)videoId done:(dispatch_block_t)done {
    self = [super init];
    if (self != nil) {
        _videoId = [videoId copy];
        _onDone = [done copy];
    }
    return self;
}
- (id)initForLoginWithDone:(dispatch_block_t)done {
    self = [self initWithVideoId:nil done:done];
    if (self != nil) {
        _login = YES;
    }
    return self;
}
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    return YES;
}
- (void)loadView {
    YTUseFullScreenLayout(self);
    [super loadView];
    [[self view] setBackgroundColor:[YTTheme background]];
    _bar = [[UIView alloc] initWithFrame:CGRectZero];
    [YTSkin paintBar:_bar];
    [[self view] addSubview:_bar];
    _close = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_close titleLabel] setFont:YTFontRegular(24)];
    [_close setTitle:@"‹" forState:UIControlStateNormal];
    [_close setTitleColor:[YTTheme primaryText] forState:UIControlStateNormal];
    [_close addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [_bar addSubview:_close];
    _barTitle = YTLabel(YTFontSemiBold(16), [YTTheme primaryText], 1);
    [_barTitle setText:_login ? YTLoc(@"Вход") : YTLoc(@"Проверка")];
    [_bar addSubview:_barTitle];
    _done = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_done titleLabel] setFont:YTFontMedium(15)];
    [_done setTitle:YTLoc(@"Готово") forState:UIControlStateNormal];
    [_done setTitleColor:[YTTheme accentBlue] forState:UIControlStateNormal];
    [_done addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    [_bar addSubview:_done];
    _hint = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 0);
    [_hint setTextAlignment:NSTextAlignmentCenter];
    [_hint setText:_login
        ? YTLoc(@"Войдите в аккаунт Google. После входа окно закроется само.")
        : YTLoc(@"Пройдите проверку и нажмите «Готово». Если поле проверки пустое — "
                @"движок этой версии iOS её не рисует.")];
    [[self view] addSubview:_hint];
    YTUseUserAgent(_login ? YTLoginUserAgent : YTChallengeUserAgent);
    if ([self modernWebAvailable]) {
        _modern = [[NSClassFromString(@"WKWebView") alloc] initWithFrame:CGRectZero];
        [_modern performSelector:@selector(setNavigationDelegate:) withObject:self];
        [_modern setBackgroundColor:[YTTheme background]];
        [[self view] addSubview:_modern];
    } else {
        _web = [[UIWebView alloc] initWithFrame:CGRectZero];
        [_web setDelegate:self];
        [_web setScalesPageToFit:YES];
        [_web setBackgroundColor:[YTTheme background]];
        [[self view] addSubview:_web];
    }
    _busy = [[YTLoadingRing alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_busy];
    NSString *address = _login
        ? [YTWebAuth loginUrl]
        : [NSString stringWithFormat:@"https://m.youtube.com/watch?v=%@", _videoId ?: @""];
    [_busy start];
    NSMutableURLRequest *request =
        [YTNetworkClass(@"NSMutableURLRequest") requestWithURL:[NSURL URLWithString:address]];
    NSLog(@"[YouTube/Проверка] Открываем %@", address);
    NSLog(@"[YouTube/Проверка] Представляемся: %@",
          _modern != nil ? @"нынешний веб-вид, имя своё"
                         : (_login ? YTLoginUserAgent : YTChallengeUserAgent));
    if (_modern != nil) {
        [_modern performSelector:@selector(loadRequest:) withObject:request];
    } else {
        [_web loadRequest:request];
    }
}
- (BOOL)modernWebAvailable {
    if (!_login) {
        return NO;
    }
    Class view = NSClassFromString(@"WKWebView");
    Class store = NSClassFromString(@"WKWebsiteDataStore");
    if (view == nil || store == nil ||
        ![store respondsToSelector:@selector(defaultDataStore)]) {
        return NO;
    }
    id jar = [store performSelector:@selector(defaultDataStore)];
    return [jar respondsToSelector:@selector(httpCookieStore)];
}
- (void)harvestModernCookies {
    Class store = NSClassFromString(@"WKWebsiteDataStore");
    id data = [store performSelector:@selector(defaultDataStore)];
    id jar = [data performSelector:@selector(httpCookieStore)];
    if (![jar respondsToSelector:@selector(getAllCookies:)]) {
        return;
    }
    __weak YTChallengeViewController *weakSelf = self;
    void (^collect)(NSArray *) = ^(NSArray *cookies) {
        id shared = [YTNetworkClass(@"NSHTTPCookieStorage") sharedHTTPCookieStorage];
        NSUInteger moved = 0;
        for (NSHTTPCookie *cookie in cookies) {
            NSString *domain = [cookie domain];
            if ([domain rangeOfString:@"youtube.com"].location == NSNotFound &&
                [domain rangeOfString:@"google.com"].location == NSNotFound) {
                continue;
            }
            [shared setCookie:cookie];
            moved++;
        }
        if (moved > 0) {
            [YTWebAuth keepSession];
        }
        YTChallengeViewController *screen = weakSelf;
        if (screen == nil) {
            return;
        }
        if (![YTWebAuth isSignedIn]) {
            if (moved != screen->_movedCookies) {
                screen->_movedCookies = moved;
                NSLog(@"[YouTube/Вход] Перенесено кук: %lu, сеанса пока нет",
                      (unsigned long)moved);
            }
            return;
        }
        NSLog(@"[YouTube/Вход] Веб-сессия получена (перенесено кук: %lu, %@)",
              (unsigned long)moved, [YTWebAuth sessionReport]);
        [YTWebAuth keepSession];
        [screen finish];
    };
    [jar performSelector:@selector(getAllCookies:) withObject:collect];
}
- (void)webView:(id)webView didFinishNavigation:(id)navigation {
    [_busy stop];
    [_busy setHidden:YES];
    id address = [webView performSelector:@selector(URL)];
    NSLog(@"[YouTube/Проверка] Загрузилось: %@",
          [address absoluteString] ?: @"адрес неизвестен");
    [self harvestModernCookies];
}
- (void)webView:(id)webView
    didFailProvisionalNavigation:(id)navigation
                       withError:(NSError *)error {
    [_busy stop];
    [_busy setHidden:YES];
    NSLog(@"[YouTube/Проверка] Не загрузилось: %@", [error localizedDescription]);
    [self harvestModernCookies];
}
- (void)webView:(id)webView didFailNavigation:(id)navigation withError:(NSError *)error {
    [self webView:webView didFailProvisionalNavigation:navigation withError:error];
}
- (void)webView:(id)webView
    decidePolicyForNavigationAction:(id)action
                    decisionHandler:(void (^)(NSInteger))decide {
    id request = [action performSelector:@selector(request)];
    NSURL *address = [request performSelector:@selector(URL)];
    NSString *scheme = [[address scheme] lowercaseString];
    BOOL web = [scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"];
    if (!web && [scheme length] > 0) {
        NSLog(@"[YouTube/Проверка] Не пускаем в «%@» — остаёмся в окне входа", scheme);
    }
    if (web && _login && _modern != nil &&
        [[[address host] lowercaseString] rangeOfString:@"youtube.com"].location != NSNotFound) {
        NSLog(@"[YouTube/Вход] Возврат на youtube.com — пускаем, чтобы куки "
              @"закрепились за доменом");
        decide(1);
        return;
    }
    if (web && _login && _modern == nil &&
        [[[address host] lowercaseString] rangeOfString:@"youtube.com"].location != NSNotFound) {
        NSLog(@"[YouTube/Вход] Google увёл на youtube.com — вход закончен, "
              @"дальше не идём");
        decide(0);
        [self harvestModernCookies];
        return;
    }
    decide(web ? 1 : 0);
}
- (void)dealloc {
    [_web setDelegate:nil];
    [_web stopLoading];
    [_modern performSelector:@selector(setNavigationDelegate:) withObject:nil];
    [_modern performSelector:@selector(stopLoading)];
    [_watch invalidate];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_login || _modern == nil || _watch != nil) {
        return;
    }
    _watch = [NSTimer scheduledTimerWithTimeInterval:2.0
                                              target:self
                                            selector:@selector(lookForSession)
                                            userInfo:nil
                                             repeats:YES];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_watch invalidate];
    _watch = nil;
}
- (void)lookForSession {
    [self harvestModernCookies];
}
- (void)cancel {
    [YTNav pop];
}
- (void)finish {
    dispatch_block_t done = _onDone;
    [YTNav pop];
    if (done != nil) {
        done();
    }
}
#pragma mark Браузер
- (void)webViewDidStartLoad:(UIWebView *)webView {
    NSLog(@"[YouTube/Проверка] Загрузка началась");
}
- (void)countCookies {
    id storage = [YTNetworkClass(@"NSHTTPCookieStorage") sharedHTTPCookieStorage];
    NSUInteger all = [[storage cookies] count];
    NSUInteger ours = 0;
    NSMutableArray *names = [NSMutableArray array];
    for (NSHTTPCookie *cookie in [storage cookies]) {
        if ([[cookie domain] rangeOfString:@"youtube.com"].location == NSNotFound &&
            [[cookie domain] rangeOfString:@"google.com"].location == NSNotFound) {
            continue;
        }
        ours++;
        if ([names count] < 8) {
            [names addObject:[cookie name]];
        }
    }
    NSLog(@"[YouTube/Вход] Куки сеанса пока нет: в хранилище %lu штук, "
          @"из них своих %lu%@%@",
          (unsigned long)all, (unsigned long)ours,
          [names count] > 0 ? @" — " : @"",
          [names count] > 0 ? [names componentsJoinedByString:@", "] : @"");
}
- (void)webViewDidFinishLoad:(UIWebView *)webView {
    [_busy stop];
    [_busy setHidden:YES];
    NSString *where = [[[webView request] URL] absoluteString];
    NSLog(@"[YouTube/Проверка] Загрузилось: %@", where ?: @"адрес неизвестен");
    if (_login) {
        if ([YTWebAuth isSignedIn]) {
            NSLog(@"[YouTube/Вход] Веб-сессия получена");
            [YTWebAuth keepSession];
            [self finish];
            return;
        }
        [self countCookies];
        return;
    }
    if (_tokenSent && [where rangeOfString:@"/sorry"].location == NSNotFound) {
        NSLog(@"[YouTube/Проверка] Пройдена, возвращаемся к ролику");
        [self finish];
        return;
    }
    if ([self sendTokenIfPresent]) {
        return;
    }
    if (_fallbackTried && [where rangeOfString:@"fallback"].location != NSNotFound) {
        BOOL empty = [[_web stringByEvaluatingJavaScriptFromString:
            @"(function(){return document.forms.length?'':'1';})()"] length] > 0;
        if (empty) {
            NSLog(@"[YouTube/Проверка] Запасная форма пуста: ни поля, ни картинки — "
                  @"проверки без JavaScript для этого ключа не отдают");
            [_hint setText:YTLoc(@"Google не отдаёт проверку в виде, который эта версия "
                                 @"iOS может показать. Пройдите её на другом устройстве "
                                 @"с тем же выходом в сеть — пометка снимается со всей "
                                 @"сети, а не с устройства.")];
            [[self view] setNeedsLayout];
        }
        return;
    }
    [self useFallbackIfNeeded];
}
#pragma mark Запасная форма
- (void)useFallbackIfNeeded {
    if (_fallbackTried) {
        return;
    }
    NSString *sitekey = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var e=document.querySelector('[data-sitekey]');"
        @"return e?e.getAttribute('data-sitekey'):'';})()"];
    if ([sitekey length] == 0) {
        [self explainPageWithoutChallenge];
        return;
    }
    _returnAction = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var f=document.forms[0];"
        @"return f?(f.action||document.location.href):'';})()"];
    _returnFields = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var f=document.forms[0];if(!f)return '';var p=[];"
        @"for(var i=0;i<f.elements.length;i++){var e=f.elements[i];"
        @"if(!e.name||e.name=='g-recaptcha-response')continue;"
        @"p.push(encodeURIComponent(e.name)+'='+encodeURIComponent(e.value||''));}"
        @"return p.join('&');})()"];
    NSString *referer = [_web stringByEvaluatingJavaScriptFromString:@"document.location.href"];
    BOOL enterprise = [[_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var h=document.documentElement.innerHTML||'';"
        @"return h.indexOf('recaptcha/enterprise')>=0?'1':'';})()"] length] > 0;
    NSString *secret = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var e=document.querySelector('[data-s]');"
        @"return e?encodeURIComponent(e.getAttribute('data-s')):'';})()"];
    NSString *version = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var t=document.getElementsByTagName('script');"
        @"for(var i=0;i<t.length;i++){var m=(t[i].src||'')"
        @".match(/recaptcha[/]releases[/]([^/]+)[/]/);"
        @"if(m&&m[1])return m[1];}return '';})()"];
    if ([version length] == 0) {
        version = [self versionFromLibrary:enterprise];
    }
    NSString *address = [NSString stringWithFormat:
        @"https://www.google.com/recaptcha/%@/fallback?k=%@"
        @"&co=aHR0cHM6Ly93d3cuZ29vZ2xlLmNvbTo0NDM.&hl=ru",
        enterprise ? @"enterprise" : @"api", sitekey];
    if ([version length] > 0) {
        address = [address stringByAppendingFormat:@"&v=%@", version];
    }
    if ([secret length] > 0) {
        address = [address stringByAppendingFormat:@"&s=%@", secret];
    }
    _fallbackTried = YES;
    NSLog(@"[YouTube/Проверка] Запасная форма: %@", address);
    NSLog(@"[YouTube/Проверка] Возврат на %@",
          [_returnAction length] > 0 ? _returnAction : @"?");
    [_busy start];
    [_busy setHidden:NO];
    [_hint setText:YTLoc(@"Выберите на картинке то, что просит подпись, и нажмите "
                         @"кнопку под ней. Проверок может быть несколько.")];
    [[self view] setNeedsLayout];
    NSMutableURLRequest *request = [YTNetworkClass(@"NSMutableURLRequest")
        requestWithURL:[NSURL URLWithString:address]];
    if ([referer length] > 0) {
        [request setValue:referer forHTTPHeaderField:@"Referer"];
    }
    [_web loadRequest:request];
}
- (void)explainPageWithoutChallenge {
    NSString *addresses = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var t=document.body?document.body.innerText||'':'';"
        @"var m=t.match(/([0-9]+[.][0-9]+[.][0-9]+[.][0-9]+)[^0-9]+"
        @"([0-9]+[.][0-9]+[.][0-9]+[.][0-9]+)/);"
        @"return m?(m[1]+' / '+m[2]):'';})()"];
    BOOL later = [[_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var t=document.body?document.body.innerText||'':'';"
        @"return (t.indexOf('позднее')>=0||t.indexOf('later')>=0)?'1':'';})()"] length] > 0;
    NSLog(@"[YouTube/Проверка] Проверки на странице нет%@%@",
          later ? @", сказано «повторите позднее»" : @"",
          [addresses length] > 0
              ? [NSString stringWithFormat:@", адреса не совпали: %@", addresses]
              : @"");
    if ([addresses length] > 0) {
        [_hint setText:YTLocF(
            @"Проверку пройти нельзя: запрос пришёл с одного адреса, а ждали "
            @"с другого (%@). Так бывает, когда трафик идёт через промежуточный "
            @"сервер со сменным выходом. Нужен путь с постоянным адресом.",
            addresses)];
    } else if (later) {
        [_hint setText:YTLoc(@"Google не предлагает проверку, а просит повторить позднее: "
                             @"с этого адреса шло слишком много запросов. Помогает только "
                             @"время или другой выход в сеть.")];
    } else {
        [_hint setText:YTLoc(@"Проверки на этой странице нет. Попробуйте позже или "
                             @"смените выход в сеть.")];
    }
    [[self view] setNeedsLayout];
}
- (NSString *)versionFromLibrary:(BOOL)enterprise {
    NSString *address = enterprise
        ? @"https://www.google.com/recaptcha/enterprise.js"
        : @"https://www.google.com/recaptcha/api.js";
    NSMutableURLRequest *request =
        YTRequest(address, NSURLRequestUseProtocolCachePolicy, 10.0);
    if (request == nil) {
        return nil;
    }
    [request setHTTPShouldHandleCookies:NO];
    YTHttpResponse *response = [YTHttp send:request bodyLimit:64 * 1024];
    if (![response isSuccessful]) {
        NSLog(@"[YouTube/Проверка] Библиотека не забралась: код %ld",
              (long)response.statusCode);
        return nil;
    }
    NSString *text = [[NSString alloc] initWithData:response.body
                                           encoding:NSUTF8StringEncoding];
    NSRange marker = [text rangeOfString:@"recaptcha/releases/"];
    if (marker.location == NSNotFound) {
        return nil;
    }
    NSString *tail = [text substringFromIndex:marker.location + marker.length];
    NSRange slash = [tail rangeOfString:@"/"];
    if (slash.location == NSNotFound || slash.location == 0) {
        return nil;
    }
    NSString *version = [tail substringToIndex:slash.location];
    NSLog(@"[YouTube/Проверка] Версия из библиотеки: %@", version);
    return version;
}
- (BOOL)sendTokenIfPresent {
    if (_tokenSent || [_returnAction length] == 0) {
        return NO;
    }
    NSString *token = [_web stringByEvaluatingJavaScriptFromString:
        @"(function(){var t=document.getElementsByTagName('textarea');"
        @"if(!t||!t.length)return '';return t[0].value||t[0].innerHTML||'';})()"];
    if ([token length] == 0) {
        return NO;
    }
    _tokenSent = YES;
    NSString *body = [NSString stringWithFormat:@"%@&g-recaptcha-response=%@",
                      _returnFields ?: @"", token];
    NSLog(@"[YouTube/Проверка] Токен получен (%lu знаков), возвращаем на %@",
          (unsigned long)[token length], _returnAction);
    NSMutableURLRequest *request = [YTNetworkClass(@"NSMutableURLRequest")
        requestWithURL:[NSURL URLWithString:_returnAction]];
    [request setHTTPMethod:@"POST"];
    [request setValue:@"application/x-www-form-urlencoded"
   forHTTPHeaderField:@"Content-Type"];
    [request setHTTPBody:[body dataUsingEncoding:NSUTF8StringEncoding]];
    [_hint setText:YTLoc(@"Проверка принята. Возвращаемся…")];
    [_busy start];
    [_busy setHidden:NO];
    [_web loadRequest:request];
    return YES;
}
- (void)webView:(UIWebView *)webView didFailLoadWithError:(NSError *)error {
    [_busy stop];
    [_busy setHidden:YES];
    NSLog(@"[YouTube/Проверка] Страница не открылась: %@", [error localizedDescription]);
}
#pragma mark Раскладка
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect box = [[self view] bounds];
    CGFloat top = YTStatusBarHeight();
    [_bar setFrame:CGRectMake(0, top, box.size.width, YTNavBarHeight)];
    [_close setFrame:CGRectMake(4, 8, 40, 40)];
    [_barTitle setFrame:CGRectMake(48, 8, box.size.width - 48 - 90, 40)];
    [_done setFrame:CGRectMake(box.size.width - 86, 8, 78, 40)];
    CGFloat y = top + YTNavBarHeight;
    CGFloat hintHeight = YTTextHeight([_hint text], [_hint font],
                                      box.size.width - 32, 0);
    [_hint setFrame:CGRectMake(16, y + 8, box.size.width - 32, hintHeight)];
    y += 8 + hintHeight + 8;
    CGRect page = CGRectMake(0, y, box.size.width, box.size.height - y);
    [_web setFrame:page];
    [_modern setFrame:page];
    [_busy setFrame:CGRectMake(box.size.width / 2 - 18, y + 40, 36, 36)];
}
@end
