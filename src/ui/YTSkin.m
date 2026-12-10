#import "YTSkin.h"
#import "YTMetrics.h"
#import "YTStrings.h"
#import "YTTheme.h"
NSString *const YTSkinFlat = @"flat";
NSString *const YTSkinClassic = @"ios6";
static NSString *const YTSkinKey = @"yt_skin";
static UIImage *YTVerticalGradient(CGFloat height,
                                   UIColor *top,
                                   UIColor *bottom,
                                   UIColor *hairTop,
                                   UIColor *hairBottom) {
    if (height <= 0) {
        return nil;
    }
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
        ? [[UIScreen mainScreen] scale] : 1.0;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1, height), NO, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = [NSArray arrayWithObjects:
        (id)[top CGColor], (id)[bottom CGColor], nil];
    CGGradientRef gradient = CGGradientCreateWithColors(space,
        (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(context, gradient,
                                CGPointMake(0, 0), CGPointMake(0, height), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGFloat hair = 1.0 / scale;
    if (hairTop != nil) {
        CGContextSetFillColorWithColor(context, [hairTop CGColor]);
        CGContextFillRect(context, CGRectMake(0, 0, 1, hair));
    }
    if (hairBottom != nil) {
        CGContextSetFillColorWithColor(context, [hairBottom CGColor]);
        CGContextFillRect(context, CGRectMake(0, height - hair, 1, hair));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
static NSMutableDictionary *YTSkinCache(void) {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSMutableDictionary alloc] init]; });
    return cache;
}
@interface YTSkinBarBacking : UIView
@end
@implementation YTSkinBarBacking
- (void)drawRect:(CGRect)rect {
    [YTSkin drawBarInRect:[self bounds]];
}
@end
@implementation YTSkinShelfView
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        [self setBackgroundColor:[UIColor clearColor]];
        [self setOpaque:NO];
        [self setUserInteractionEnabled:NO];
        [self setContentMode:UIViewContentModeRedraw];
    }
    return self;
}
- (void)drawRect:(CGRect)rect {
    [YTSkin drawHeaderInRect:[self bounds]];
}
@end
@implementation YTSkin
+ (void)dropCache {
    @synchronized (YTSkinCache()) {
        [YTSkinCache() removeAllObjects];
    }
}
+ (NSString *)current {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:YTSkinKey];
    return [saved isEqualToString:YTSkinClassic] ? YTSkinClassic : YTSkinFlat;
}
+ (void)setCurrent:(NSString *)skin {
    [[NSUserDefaults standardUserDefaults]
        setObject:([skin isEqualToString:YTSkinClassic] ? YTSkinClassic : YTSkinFlat)
           forKey:YTSkinKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    NSLog(@"[YouTube/Оформление] Выбрано: %@", [self titleFor:skin]);
    [self dropCache];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:YTThemeChangedNotification object:nil];
}
+ (BOOL)isClassic {
    return [[self current] isEqualToString:YTSkinClassic];
}
+ (NSArray *)options {
    return [NSArray arrayWithObjects:YTSkinFlat, YTSkinClassic, nil];
}
+ (NSString *)titleFor:(NSString *)skin {
    return [skin isEqualToString:YTSkinClassic]
        ? YTLoc(@"Как в iOS 6") : YTLoc(@"Обычное");
}
+ (NSString *)hintFor:(NSString *)skin {
    return [skin isEqualToString:YTSkinClassic]
        ? YTLoc(@"Объёмное оформление той эпохи: градиенты на полосах, "
                @"фаски у кнопок, светлый фон под карточками")
        : YTLoc(@"Плоское, как у нынешнего YouTube");
}
#pragma mark Картинки набора
+ (UIImage *)assetNamed:(NSString *)name {
    if ([name length] == 0 || ![self isClassic]) {
        return nil;
    }
    NSString *skin = [self current];
    NSString *library = [NSSearchPathForDirectoriesInDomains(
        NSLibraryDirectory, NSUserDomainMask, YES) lastObject];
    NSArray *roots = [NSArray arrayWithObjects:
        [library stringByAppendingPathComponent:@"Skins"],
        [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Skins"],
        nil];
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
        ? [[UIScreen mainScreen] scale] : 1.0;
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSString *root in roots) {
        NSString *folder = [root stringByAppendingPathComponent:skin];
        if (scale > 1.5) {
            NSArray *doubles = [NSArray arrayWithObjects:
                [NSString stringWithFormat:@"%@@2x.png", name],
                [NSString stringWithFormat:@"%@_2x.png", name], nil];
            for (NSString *twice in doubles) {
                NSString *path = [folder stringByAppendingPathComponent:twice];
                if ([files fileExistsAtPath:path]) {
                    UIImage *raw = [UIImage imageWithContentsOfFile:path];
                    if (raw != nil && [raw respondsToSelector:@selector(CGImage)]) {
                        return [UIImage imageWithCGImage:[raw CGImage]
                                                   scale:2.0
                                             orientation:UIImageOrientationUp];
                    }
                    return raw;
                }
            }
        }
        NSString *plain = [folder stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@.png", name]];
        if ([files fileExistsAtPath:plain]) {
            return [UIImage imageWithContentsOfFile:plain];
        }
    }
    return nil;
}
#pragma mark Значки
+ (NSDictionary *)iconMap {
    static NSDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = [NSDictionary dictionaryWithObjectsAndKeys:
            @"play", @"pl_play",
            @"pause", @"pl_pause",
            @"replay", @"pl_replay",
            @"like_watch", @"pl_like",
            @"like_watch_selected", @"pl_like_on",
            @"dislike_watch", @"pl_dislike",
            @"dislike_watch_selected", @"pl_dislike_on",
            @"fullscreen_portrait", @"pl_fullscreen",
            @"smallscreen", @"pl_exit_fullscreen",
            @"collapse", @"pl_collapse",
            @"back_arrow", @"pl_back",
            @"settings_guide", @"pl_settings",
            @"cc", @"languages",
            @"action_watch", @"share",
            @"search", @"search",
            @"search_voice", @"microphone",
            @"logo", @"ytlogo",
            @"subscriptions_guide", @"tab_home",
            @"subscriptions_guide_selected", @"tab_home_on",
            @"playlists_guide", @"tab_subs",
            @"playlists_guide_selected", @"tab_subs_on",
            @"entertainment_guide", @"tab_shorts",
            @"entertainment_guide_selected", @"tab_shorts_on",
            @"account_guide", @"tab_you",
            @"account_guide_selected", @"tab_you_on",
            @"history_guide", @"pl_download",
            @"unsubscribe", @"unsubscribe",
            @"artist_info", @"info",
            @"feed_error", @"failed_loading",
            nil];
    });
    return map;
}
+ (CGRect)inkBoundsOf:(UIImage *)image {
    CGSize size = [image size];
    if (size.width <= 0 || size.height <= 0) {
        return CGRectMake(0, 0, 1, 1);
    }
    CGFloat step = MAX(size.width, size.height) / 40.0;
    if (step < 1.0) {
        step = 1.0;
    }
    NSUInteger width = (NSUInteger)ceil(size.width / step);
    NSUInteger height = (NSUInteger)ceil(size.height / step);
    if (width == 0 || height == 0) {
        return CGRectMake(0, 0, size.width, size.height);
    }
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate([pixels mutableBytes],
        width, height, 8, width * 4, space,
        kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (context == NULL) {
        return CGRectMake(0, 0, size.width, size.height);
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), [image CGImage]);
    CGContextRelease(context);
    const unsigned char *bytes = (const unsigned char *)[pixels bytes];
    NSInteger minX = (NSInteger)width;
    NSInteger minY = (NSInteger)height;
    NSInteger maxX = -1;
    NSInteger maxY = -1;
    for (NSUInteger y = 0; y < height; y++) {
        for (NSUInteger x = 0; x < width; x++) {
            if (bytes[(y * width + x) * 4 + 3] <= 8) {
                continue;
            }
            if ((NSInteger)x < minX) { minX = (NSInteger)x; }
            if ((NSInteger)x > maxX) { maxX = (NSInteger)x; }
            if ((NSInteger)y < minY) { minY = (NSInteger)y; }
            if ((NSInteger)y > maxY) { maxY = (NSInteger)y; }
        }
    }
    if (maxX < minX || maxY < minY) {
        return CGRectMake(0, 0, size.width, size.height);
    }
    CGFloat scaleX = size.width / (CGFloat)width;
    CGFloat scaleY = size.height / (CGFloat)height;
    CGFloat top = (CGFloat)((NSInteger)height - 1 - maxY) * scaleY;
    return CGRectMake((CGFloat)minX * scaleX, top,
                      (CGFloat)(maxX - minX + 1) * scaleX,
                      (CGFloat)(maxY - minY + 1) * scaleY);
}
+ (UIImage *)embossed:(UIImage *)flat {
    CGSize size = [flat size];
    if (size.width <= 0 || size.height <= 0) {
        return flat;
    }
    BOOL night = [YTTheme isDark];
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
        ? [[UIScreen mainScreen] scale] : 1.0;
    UIGraphicsBeginImageContextWithOptions(size, NO, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect box = CGRectMake(0, 0, size.width, size.height);
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, 0, 1);
    CGContextSetAlpha(context, night ? 0.9 : 0.75);
    [YTTintedImage(flat, night ? YTColor(0x000000) : YTColor(0xFFFFFF))
        drawInRect:box];
    CGContextRestoreGState(context);
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, 0, size.height);
    CGContextScaleCTM(context, 1, -1);
    CGContextClipToMask(context, box, [flat CGImage]);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *shades = night
        ? [NSArray arrayWithObjects:(id)[YTColor(0xFFFFFF) CGColor],
                                    (id)[YTColor(0x9A9A9A) CGColor], nil]
        : [NSArray arrayWithObjects:(id)[YTColor(0x6E6E6E) CGColor],
                                    (id)[YTColor(0x2C2C2C) CGColor], nil];
    CGGradientRef gradient = CGGradientCreateWithColors(space,
        (__bridge CFArrayRef)shades, NULL);
    CGContextDrawLinearGradient(context, gradient,
        CGPointMake(0, size.height), CGPointMake(0, 0), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGContextRestoreGState(context);
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result ?: flat;
}
+ (UIImage *)iconNamed:(NSString *)name dark:(BOOL)dark {
    if (![self isClassic] || [name length] == 0) {
        return nil;
    }
    NSString *theirs = [[self iconMap] objectForKey:name];
    if (theirs == nil) {
        NSString *key = [NSString stringWithFormat:@"~%@|%d", name, dark ? 1 : 0];
        @synchronized (YTSkinCache()) {
            id kept = [YTSkinCache() objectForKey:key];
            if (kept != nil) {
                return (kept == [NSNull null]) ? nil : kept;
            }
        }
        UIImage *flat = YTImage([name stringByAppendingString:
            (dark ? @"_dark" : @"_light")]);
        UIImage *relief = (flat != nil) ? [self embossed:flat] : nil;
        @synchronized (YTSkinCache()) {
            [YTSkinCache() setObject:(relief ?: (id)[NSNull null]) forKey:key];
        }
        return relief;
    }
    NSString *key = [NSString stringWithFormat:@"%@|%d", name, dark ? 1 : 0];
    @synchronized (YTSkinCache()) {
        id kept = [YTSkinCache() objectForKey:key];
        if (kept != nil) {
            return (kept == [NSNull null]) ? nil : kept;
        }
    }
    UIImage *found = [self assetNamed:[theirs stringByAppendingString:
        (dark ? @"_dark" : @"_light")]];
    if (found == nil) {
        found = [self assetNamed:theirs];
    }
    if (found == nil) {
        @synchronized (YTSkinCache()) {
            [YTSkinCache() setObject:[NSNull null] forKey:key];
        }
        return nil;
    }
    UIImage *ours = YTImage([name stringByAppendingString:
        (dark ? @"_dark" : @"_light")]);
    CGSize want = (ours != nil) ? [ours size] : [found size];
    if (want.width <= 0 || want.height <= 0) {
        return found;
    }
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
        ? [[UIScreen mainScreen] scale] : 1.0;
    CGRect ink = [self inkBoundsOf:found];
    UIGraphicsBeginImageContextWithOptions(want, NO, scale);
    CGFloat ratio = MIN(want.width / ink.size.width,
                        want.height / ink.size.height);
    CGSize fit = CGSizeMake(floor(ink.size.width * ratio),
                            floor(ink.size.height * ratio));
    CGFloat left = floor((want.width - fit.width) / 2);
    CGFloat top = floor((want.height - fit.height) / 2);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(left, top, fit.width, fit.height));
    [found drawInRect:CGRectMake(left - ink.origin.x * ratio,
                                 top - ink.origin.y * ratio,
                                 [found size].width * ratio,
                                 [found size].height * ratio)];
    CGContextRestoreGState(context);
    UIImage *sized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    UIImage *result = sized ?: found;
    @synchronized (YTSkinCache()) {
        [YTSkinCache() setObject:result forKey:key];
    }
    return result;
}
#pragma mark Рисование
+ (void)barTop:(UIColor **)top
        bottom:(UIColor **)bottom
          hair:(UIColor **)hair
         under:(UIColor **)under {
    BOOL dark = [YTTheme isDark];
    *top = dark ? YTColor(0x4A4A4A) : YTColor(0xFDFDFD);
    *bottom = dark ? YTColor(0x1C1C1C) : YTColor(0xC4C9D1);
    *hair = dark ? YTColor(0x6E6E6E) : YTColor(0xFFFFFF);
    *under = dark ? YTColor(0x000000) : YTColor(0x8A8F96);
}
+ (void)drawBarInRect:(CGRect)box {
    if (box.size.height <= 0 || box.size.width <= 0) {
        return;
    }
    UIImage *ready = [self assetNamed:@"titlebar"];
    if (ready != nil) {
        [ready drawInRect:box];
    } else {
        UIColor *top = nil;
        UIColor *bottom = nil;
        UIColor *hair = nil;
        UIColor *under = nil;
        [self barTop:&top bottom:&bottom hair:&hair under:&under];
        UIImage *paint = YTVerticalGradient(box.size.height, top, bottom, hair, under);
        [paint drawInRect:box];
    }
    [self glossInContext:UIGraphicsGetCurrentContext() box:box radius:0 strength:0.12];
}
+ (void)paintBar:(UIView *)view {
    if (view == nil) {
        return;
    }
    YTSkinBarBacking *backing = nil;
    for (UIView *child in [view subviews]) {
        if ([child isKindOfClass:[YTSkinBarBacking class]]) {
            backing = (YTSkinBarBacking *)child;
            break;
        }
    }
    if (![self isClassic]) {
        [backing removeFromSuperview];
        [view setBackgroundColor:[YTTheme background]];
        return;
    }
    if (backing == nil) {
        backing = [[YTSkinBarBacking alloc] initWithFrame:[view bounds]];
        [backing setUserInteractionEnabled:NO];
        [backing setContentMode:UIViewContentModeRedraw];
        [backing setAutoresizingMask:UIViewAutoresizingFlexibleWidth |
                                     UIViewAutoresizingFlexibleHeight];
        [view insertSubview:backing atIndex:0];
    }
    [backing setFrame:[view bounds]];
    [backing setNeedsDisplay];
    [view setBackgroundColor:[YTTheme surface]];
}
+ (void)pathInContext:(CGContextRef)context box:(CGRect)box radius:(CGFloat)radius {
    CGFloat r = MIN(radius, MIN(box.size.width, box.size.height) / 2);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, CGRectGetMinX(box) + r, CGRectGetMinY(box));
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMaxY(box), r);
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMaxY(box), r);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMinY(box), r);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMinY(box), r);
    CGContextClosePath(context);
}
+ (BOOL)drawRaisedInRect:(CGRect)box radius:(CGFloat)radius dark:(BOOL)dark {
    if (![self isClassic] || box.size.width <= 0 || box.size.height <= 0) {
        return NO;
    }
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL) {
        return NO;
    }
    BOOL night = [YTTheme isDark];
    BOOL wantDark = (night != dark);
    UIImage *ready = [self assetNamed:(wantDark ? @"button_dark" : @"button_light")];
    CGContextSaveGState(context);
    [self pathInContext:context box:box radius:radius];
    CGContextClip(context);
    if (ready != nil) {
        CGFloat cap = floor([ready size].width / 2);
        [[ready stretchableImageWithLeftCapWidth:cap topCapHeight:0]
            drawInRect:box];
        CGContextRestoreGState(context);
        [self glossInContext:context box:box radius:radius
                    strength:(wantDark ? 0.16 : 0.45)];
        return YES;
    }
    UIColor *top = wantDark ? YTColor(0x5A5A5A) : YTColor(0xFDFDFD);
    UIColor *bottom = wantDark ? YTColor(0x232323) : YTColor(0xD2D7DE);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = [NSArray arrayWithObjects:
        (id)[top CGColor], (id)[bottom CGColor], nil];
    CGGradientRef gradient = CGGradientCreateWithColors(space,
        (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(context, gradient,
        CGPointMake(0, CGRectGetMinY(box)),
        CGPointMake(0, CGRectGetMaxY(box)), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGContextRestoreGState(context);
    [self glossInContext:context box:box radius:radius
                strength:(wantDark ? 0.16 : 0.45)];
    CGFloat hair = 1.0 / ([[UIScreen mainScreen]
        respondsToSelector:@selector(scale)] ? [[UIScreen mainScreen] scale] : 1.0);
    CGContextSaveGState(context);
    [self pathInContext:context
                    box:CGRectInset(box, hair / 2, hair / 2)
                 radius:radius];
    CGContextSetLineWidth(context, hair);
    CGContextSetStrokeColorWithColor(context,
        [(wantDark ? YTColor(0x111111) : YTColor(0x8A8F96)) CGColor]);
    CGContextStrokePath(context);
    CGContextRestoreGState(context);
    return YES;
}
+ (BOOL)drawCardInRect:(CGRect)box {
    if (![self isClassic] || box.size.width <= 0 || box.size.height <= 0) {
        return NO;
    }
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL) {
        return NO;
    }
    BOOL night = [YTTheme isDark];
    CGFloat hair = 1.0 / ([[UIScreen mainScreen]
        respondsToSelector:@selector(scale)] ? [[UIScreen mainScreen] scale] : 1.0);
    CGContextSaveGState(context);
    CGContextSetShadowWithColor(context, CGSizeMake(0, 2), 4.0,
        [(night ? YTColor(0xE0000000) : YTColor(0x66000000)) CGColor]);
    [self pathInContext:context box:box radius:6];
    CGContextSetFillColorWithColor(context, [[YTTheme surface] CGColor]);
    CGContextFillPath(context);
    CGContextRestoreGState(context);
    UIImage *ready = night ? nil : [self assetNamed:@"cell_background_browse"];
    CGContextSaveGState(context);
    [self pathInContext:context box:box radius:6];
    CGContextClip(context);
    if (ready != nil) {
        CGFloat cap = floor([ready size].width / 2);
        [[ready stretchableImageWithLeftCapWidth:cap
                                    topCapHeight:floor([ready size].height / 2)]
            drawInRect:box];
    } else {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *shades = night
            ? [NSArray arrayWithObjects:(id)[YTColor(0x505050) CGColor],
                                        (id)[YTColor(0x242424) CGColor], nil]
            : [NSArray arrayWithObjects:(id)[YTColor(0xFFFFFF) CGColor],
                                        (id)[YTColor(0xD3D9E0) CGColor], nil];
        CGGradientRef gradient = CGGradientCreateWithColors(space,
            (__bridge CFArrayRef)shades, NULL);
        CGContextDrawLinearGradient(context, gradient,
            CGPointMake(0, CGRectGetMinY(box)),
            CGPointMake(0, CGRectGetMaxY(box)), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    }
    CGContextRestoreGState(context);
    [self glossInContext:context box:box radius:6 strength:(night ? 0.14 : 0.40)];
    CGContextSaveGState(context);
    [self pathInContext:context box:box radius:6];
    CGContextClip(context);
    CGContextSetFillColorWithColor(context,
        [(night ? YTColor(0x80FFFFFF) : YTColor(0xF2FFFFFF)) CGColor]);
    CGContextFillRect(context, CGRectMake(CGRectGetMinX(box), CGRectGetMinY(box),
                                          box.size.width, hair));
    CGContextSetFillColorWithColor(context,
        [(night ? YTColor(0xB3000000) : YTColor(0x99A8AEB6)) CGColor]);
    CGContextFillRect(context, CGRectMake(CGRectGetMinX(box),
                                          CGRectGetMaxY(box) - hair * 2,
                                          box.size.width, hair));
    CGContextRestoreGState(context);
    CGContextSaveGState(context);
    [self pathInContext:context
                    box:CGRectInset(box, hair / 2, hair / 2)
                 radius:6];
    CGContextSetLineWidth(context, hair);
    CGContextSetStrokeColorWithColor(context,
        [(night ? YTColor(0x0A0A0A) : YTColor(0x8F959D)) CGColor]);
    CGContextStrokePath(context);
    CGContextRestoreGState(context);
    return YES;
}
+ (BOOL)dressTrack:(UIImageView *)track
              fill:(UIImageView *)fill
              knob:(UIImageView *)knob {
    if (![self isClassic]) {
        [track setImage:nil];
        [fill setImage:nil];
        [knob setImage:nil];
        return NO;
    }
    UIImage *bed = [self assetNamed:@"track"];
    UIImage *done = [self assetNamed:@"played"];
    UIImage *dot = [self assetNamed:@"scrubber"];
    if (bed == nil || done == nil || dot == nil) {
        return NO;
    }
    [track setImage:[bed stretchableImageWithLeftCapWidth:
        floor([bed size].width / 2) topCapHeight:0]];
    [fill setImage:[done stretchableImageWithLeftCapWidth:
        floor([done size].width / 2) topCapHeight:0]];
    [knob setImage:dot];
    [track setBackgroundColor:[UIColor clearColor]];
    [fill setBackgroundColor:[UIColor clearColor]];
    [knob setBackgroundColor:[UIColor clearColor]];
    [[track layer] setCornerRadius:0];
    [[fill layer] setCornerRadius:0];
    [[knob layer] setCornerRadius:0];
    return YES;
}
+ (void)glossInContext:(CGContextRef)context
                   box:(CGRect)box
                radius:(CGFloat)radius
              strength:(CGFloat)strength {
    if (context == NULL || strength <= 0 || box.size.height < 6) {
        return;
    }
    CGContextSaveGState(context);
    [self pathInContext:context box:box radius:radius];
    CGContextClip(context);
    CGRect upper = CGRectMake(CGRectGetMinX(box), CGRectGetMinY(box),
                              box.size.width, floor(box.size.height / 2));
    CGContextClipToRect(context, upper);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat parts[8] = { 1, 1, 1, strength,  1, 1, 1, strength * 0.2 };
    CGFloat spots[2] = { 0, 1 };
    CGGradientRef gradient = CGGradientCreateWithColorComponents(space, parts, spots, 2);
    CGContextDrawLinearGradient(context, gradient,
        CGPointMake(0, CGRectGetMinY(upper)),
        CGPointMake(0, CGRectGetMaxY(upper)), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGContextRestoreGState(context);
}
+ (BOOL)drawHeaderInRect:(CGRect)box {
    if (![self isClassic] || box.size.width <= 0 || box.size.height <= 0) {
        return NO;
    }
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL) {
        return NO;
    }
    UIImage *ready = [self assetNamed:@"header_background"];
    if (ready != nil) {
        [ready drawInRect:box];
        return YES;
    }
    CGFloat hair = 1.0 / ([[UIScreen mainScreen]
        respondsToSelector:@selector(scale)] ? [[UIScreen mainScreen] scale] : 1.0);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *shades = [NSArray arrayWithObjects:
        (id)[YTColor(0x4A4A4A) CGColor], (id)[YTColor(0x232323) CGColor], nil];
    CGGradientRef gradient = CGGradientCreateWithColors(space,
        (__bridge CFArrayRef)shades, NULL);
    CGContextSaveGState(context);
    CGContextClipToRect(context, box);
    CGContextDrawLinearGradient(context, gradient,
        CGPointMake(0, CGRectGetMinY(box)),
        CGPointMake(0, CGRectGetMaxY(box)), 0);
    CGContextRestoreGState(context);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGContextSetFillColorWithColor(context, [YTColor(0x6E6E6E) CGColor]);
    CGContextFillRect(context, CGRectMake(CGRectGetMinX(box), CGRectGetMinY(box),
                                          box.size.width, hair));
    CGContextSetFillColorWithColor(context, [YTColor(0x0D0D0D) CGColor]);
    CGContextFillRect(context, CGRectMake(CGRectGetMinX(box),
                                          CGRectGetMaxY(box) - hair,
                                          box.size.width, hair));
    return YES;
}
+ (void)paintRaised:(UIView *)view radius:(CGFloat)radius {
    if (view == nil) {
        return;
    }
    if (![self isClassic]) {
        return;
    }
    CGFloat height = [view bounds].size.height;
    if (height <= 0) {
        return;
    }
    BOOL dark = [YTTheme isDark];
    UIImage *paint = YTVerticalGradient(height,
        dark ? YTColor(0x5A5A5A) : YTColor(0xFFFFFF),
        dark ? YTColor(0x2E2E2E) : YTColor(0xD7DBE0),
        dark ? YTColor(0x7A7A7A) : YTColor(0xFFFFFF),
        nil);
    if (paint == nil) {
        return;
    }
    [view setBackgroundColor:[UIColor colorWithPatternImage:paint]];
    [[view layer] setCornerRadius:radius];
    [[view layer] setBorderWidth:1.0 / ([[UIScreen mainScreen]
        respondsToSelector:@selector(scale)] ? [[UIScreen mainScreen] scale] : 1.0)];
    [[view layer] setBorderColor:[(dark ? YTColor(0x111111)
                                        : YTColor(0x9AA0A8)) CGColor]];
}
#pragma mark Демо-снимок
+ (UIImage *)previewFor:(NSString *)skin size:(CGSize)size {
    if (size.width <= 0 || size.height <= 0) {
        return nil;
    }
    BOOL classic = [skin isEqualToString:YTSkinClassic];
    BOOL dark = [YTTheme isDark];
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
        ? [[UIScreen mainScreen] scale] : 1.0;
    UIGraphicsBeginImageContextWithOptions(size, YES, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIColor *page = classic
        ? (dark ? YTColor(0x1B1B1B) : YTColor(0xC8CDD4))
        : (dark ? YTColor(0x0F0F0F) : YTColor(0xFFFFFF));
    UIColor *card = classic
        ? (dark ? YTColor(0x2A2A2A) : YTColor(0xFFFFFF))
        : (dark ? YTColor(0x0F0F0F) : YTColor(0xFFFFFF));
    UIColor *ink = dark ? YTColor(0xFFFFFF) : YTColor(0x1A1A1A);
    UIColor *faint = dark ? YTColor(0x555555) : YTColor(0xBFC4CB);
    CGContextSetFillColorWithColor(context, [page CGColor]);
    CGContextFillRect(context, CGRectMake(0, 0, size.width, size.height));
    CGFloat bar = floor(size.height * 0.14);
    if (classic) {
        [self drawBarInRect:CGRectMake(0, 0, size.width, bar)];
    } else {
        CGContextSetFillColorWithColor(context,
            [(dark ? YTColor(0x0F0F0F) : YTColor(0xFFFFFF)) CGColor]);
        CGContextFillRect(context, CGRectMake(0, 0, size.width, bar));
    }
    CGContextSetFillColorWithColor(context, [YTColor(0xFF0000) CGColor]);
    CGContextFillRect(context, CGRectMake(6, bar / 2 - 3, 16, 7));
    CGFloat side = classic ? 6 : 4;
    CGFloat cardTop = bar + 6;
    CGFloat cardWidth = size.width - side * 2;
    CGFloat thumb = floor(cardWidth * 0.42);
    if (classic) {
        CGContextSetFillColorWithColor(context, [card CGColor]);
        CGContextFillRect(context, CGRectMake(side, cardTop, cardWidth,
                                              thumb + 22));
        CGContextSetStrokeColorWithColor(context, [faint CGColor]);
        CGContextStrokeRect(context, CGRectMake(side + 0.5, cardTop + 0.5,
                                                cardWidth - 1, thumb + 21));
    }
    CGContextSetFillColorWithColor(context,
        [(dark ? YTColor(0x000000) : YTColor(0xB6BBC2)) CGColor]);
    CGContextFillRect(context, CGRectMake(side + (classic ? 4 : 0),
                                          cardTop + (classic ? 4 : 0),
                                          cardWidth - (classic ? 8 : 0), thumb));
    CGContextSetFillColorWithColor(context, [ink CGColor]);
    CGContextFillRect(context, CGRectMake(side + (classic ? 4 : 0),
                                          cardTop + thumb + 8,
                                          cardWidth * 0.7, 3));
    CGContextSetFillColorWithColor(context, [faint CGColor]);
    CGContextFillRect(context, CGRectMake(side + (classic ? 4 : 0),
                                          cardTop + thumb + 14,
                                          cardWidth * 0.45, 3));
    CGFloat tabs = floor(size.height * 0.13);
    CGFloat tabsTop = size.height - tabs;
    if (classic) {
        [self drawBarInRect:CGRectMake(0, tabsTop, size.width, tabs)];
    } else {
        CGContextSetFillColorWithColor(context,
            [(dark ? YTColor(0x0F0F0F) : YTColor(0xFFFFFF)) CGColor]);
        CGContextFillRect(context, CGRectMake(0, tabsTop, size.width, tabs));
        CGContextSetFillColorWithColor(context, [faint CGColor]);
        CGContextFillRect(context, CGRectMake(0, tabsTop, size.width, 0.5));
    }
    for (NSInteger i = 0; i < 4; i++) {
        CGFloat step = size.width / 4;
        CGFloat middle = step * i + step / 2;
        CGContextSetFillColorWithColor(context,
            [(i == 0 ? ink : faint) CGColor]);
        CGContextFillRect(context, CGRectMake(middle - 4, tabsTop + tabs / 2 - 4,
                                              8, 8));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
@end
