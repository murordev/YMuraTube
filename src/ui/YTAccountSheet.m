#import "YTAccountSheet.h"
#import "YTStrings.h"
#import "YTApi.h"
#import "YTAuth.h"
#import "YTSettingsSheet.h"
#import "YTUtil.h"
@implementation YTAccountSheet
static YTSettingsSheet *YTAccountPanel = nil;
static BOOL YTAccountBusy = NO;
+ (void)openIn:(UIView *)host {
    if (host == nil) {
        return;
    }
    if (![YTAuth isSignedIn]) {
        NSLog(@"[YouTube/Аккаунт] Список каналов просят, но мы не вошли");
        return;
    }
    if (YTAccountBusy || [YTAccountPanel isOpen]) {
        return;
    }
    NSLog(@"[YouTube/Аккаунт] Открываем список каналов");
    YTAccountBusy = YES;
    YTAsync(^{
        NSArray *accounts = [YTApi accountsList];
        YTMain(^{
            YTAccountBusy = NO;
            [self show:accounts in:host];
        });
    });
}
+ (void)raiseIn:(UIView *)host {
    if (YTAccountPanel == nil || [YTAccountPanel superview] != host) {
        return;
    }
    [host bringSubviewToFront:YTAccountPanel];
}
+ (void)show:(NSArray *)accounts in:(UIView *)host {
    if ([accounts count] < 2) {
        NSLog(@"[YouTube/Аккаунт] Каналов в учётной записи: %u — "
              @"выбирать не из чего", (unsigned)[accounts count]);
        return;
    }
    NSString *chosen = [YTApi activeAccountPage];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *account in accounts) {
        NSString *page = [account objectForKey:@"page"];
        BOOL current = ([chosen length] > 0)
            ? [page isEqualToString:chosen]
            : [[account objectForKey:@"primary"] boolValue];
        NSString *under = [account objectForKey:@"handle"];
        if ([under length] == 0) {
            under = YTLoc(@"Профиль аккаунта");
        }
        [rows addObject:[YTSheetRow account:[account objectForKey:@"name"]
                                   subtitle:under
                                     avatar:[account objectForKey:@"avatar"]
                                     picked:current
                                     action:^{
            [self switchTo:account];
        }]];
    }
    if (YTAccountPanel == nil) {
        YTAccountPanel = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    [YTAccountPanel setTitle:YTLoc(@"Аккаунты") rows:rows];
    [YTAccountPanel openIn:host];
}
+ (void)switchTo:(NSDictionary *)account {
    [YTAccountPanel close];
    NSString *page = [account objectForKey:@"page"];
    if ([page length] == 0) {
        NSLog(@"[YouTube/Аккаунт] У канала «%@» нет приметы владельца — "
              @"переключиться нечем", [account objectForKey:@"name"]);
        return;
    }
    [YTApi setActiveAccountPage:page
                       datasync:[account objectForKey:@"datasync"]];
}
@end
