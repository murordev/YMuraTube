#import <UIKit/UIKit.h>
#import "YTAppDelegate.h"
static void YTAdoptSystemPreferences(void) {
    NSArray *places = [NSArray arrayWithObjects:
        [NSHomeDirectory() stringByAppendingPathComponent:
            @"Library/Preferences/.GlobalPreferences.plist"],
        @"/var/mobile/Library/Preferences/.GlobalPreferences.plist",
        nil];
    NSDictionary *global = nil;
    for (NSString *path in places) {
        global = [NSDictionary dictionaryWithContentsOfFile:path];
        if (global != nil) {
            NSLog(@"[YouTube/Настройки] Общие настройки прочитаны: %@", path);
            break;
        }
    }
    if (global == nil) {
        NSLog(@"[YouTube/Настройки] Общие настройки не читаются — язык "
              @"и клавиатуры останутся такими, какими их видит система");
        return;
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *adopted = @"";
    NSArray *keys = [NSArray arrayWithObjects:
        @"AppleLanguages", @"AppleKeyboards", @"AppleLocale", nil];
    for (NSString *key in keys) {
        id value = [global objectForKey:key];
        if (value == nil) {
            continue;
        }
        [defaults setObject:value forKey:key];
        adopted = [adopted stringByAppendingFormat:
            adopted.length > 0 ? @", %@" : @"%@", key];
    }
    [defaults synchronize];
    NSArray *languages = [global objectForKey:@"AppleLanguages"];
    NSLog(@"[YouTube/Настройки] Перенесено: %@ (язык %@, всего языков %lu)",
          adopted.length > 0 ? adopted : @"ничего",
          [global objectForKey:@"AppleLocale"] ?: @"неизвестен",
          (unsigned long)[languages count]);
}
int main(int argc, char *argv[]) {
    @autoreleasepool {
        YTAdoptSystemPreferences();
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([YTAppDelegate class]));
    }
}
