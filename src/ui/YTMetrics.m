#import "YTMetrics.h"
#import "YTText.h"
#import "YTSkin.h"
#import "YTTheme.h"
const CGFloat YTTabBarHeight   = 50;
const CGFloat YTTabBarDivider  = 2;
const CGFloat YTNavBarHeight   = 56;
const CGFloat YTChipsBarHeight = 48;
const CGFloat YTChipHeight     = 36;
const CGFloat YTChipRadius     = 9;
const CGFloat YTChipPadding    = 14;
const CGFloat YTFeedPadding    = 8;
const CGFloat YTCardSpacing    = 16;
const CGFloat YTThumbRadius    = 8;
const CGFloat YTCardAvatar     = 36;
const CGFloat YTCardWidth      = 360;
#pragma mark Шрифты
static UIFont *YTFont(NSString *name, CGFloat size, BOOL heavy) {
    UIFont *font = [UIFont fontWithName:name size:size];
    if (font != nil) {
        return font;
    }
    return heavy ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
}
UIFont *YTFontRegular(CGFloat size)  { return YTFont(@"Roboto-Regular",  size, NO);  }
UIFont *YTFontMedium(CGFloat size)   { return YTFont(@"Roboto-Medium",   size, NO);  }
UIFont *YTFontSemiBold(CGFloat size) { return YTFont(@"Roboto-SemiBold", size, YES); }
UIFont *YTFontBold(CGFloat size)     { return YTFont(@"Roboto-Bold",     size, YES); }
UIFont *YTMFontDisplayRegular(CGFloat size)  { return YTFont(@"YouTubeSans-Regular",  size, NO);  }
UIFont *YTMFontDisplayMedium(CGFloat size)   { return YTFont(@"YouTubeSans-Medium",   size, NO);  }
UIFont *YTMFontDisplaySemiBold(CGFloat size) { return YTFont(@"YouTubeSans-SemiBold", size, YES); }
UIFont *YTMFontDisplayBold(CGFloat size)     { return YTFont(@"YouTubeSans-Bold",     size, YES); }
#pragma mark Значки
static NSMutableDictionary *YTIconCache(void) {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSMutableDictionary alloc] init]; });
    return cache;
}
void YTIconCacheDrop(void) {
    @synchronized (YTIconCache()) {
        [YTIconCache() removeAllObjects];
    }
}
static UIImage *YTLoadImage(NSString *base) {
    CGFloat screenScale = 1;
    if ([[UIScreen mainScreen] respondsToSelector:@selector(scale)]) {
        screenScale = [[UIScreen mainScreen] scale];
    }
    NSInteger start = (NSInteger)ceil(screenScale);
    if (start < 1) { start = 1; }
    if (start > 3) { start = 3; }
    for (NSInteger scale = start; scale >= 1; scale--) {
        NSString *name = scale > 1
            ? [NSString stringWithFormat:@"%@@%ldx", base, (long)scale]
            : base;
        NSString *path = [[NSBundle mainBundle] pathForResource:name
                                                         ofType:@"png"
                                                    inDirectory:@"Assets"];
        if (path == nil) {
            continue;
        }
        UIImage *raw = [UIImage imageWithContentsOfFile:path];
        if (raw == nil) {
            continue;
        }
        if ([UIImage respondsToSelector:@selector(imageWithCGImage:scale:orientation:)]) {
            return [UIImage imageWithCGImage:[raw CGImage]
                                       scale:scale
                                 orientation:UIImageOrientationUp];
        }
        return raw;
    }
    NSLog(@"[YouTube/Значки] Не найден значок %@", base);
    return nil;
}
UIImage *YTImage(NSString *name) {
    if ([name length] == 0) {
        return nil;
    }
    @synchronized (YTIconCache()) {
        UIImage *cached = [YTIconCache() objectForKey:name];
        if (cached != nil) {
            return cached;
        }
        UIImage *image = YTLoadImage(name);
        if (image != nil) {
            [YTIconCache() setObject:image forKey:name];
        }
        return image;
    }
}
UIImage *YTTintedImage(UIImage *picture, UIColor *color) {
    if (picture == nil || color == nil) {
        return picture;
    }
    CGSize size = [picture size];
    if (size.width <= 0 || size.height <= 0) {
        return picture;
    }
    UIGraphicsBeginImageContextWithOptions(size, NO, [picture scale]);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect box = CGRectMake(0, 0, size.width, size.height);
    [picture drawInRect:box];
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    CGContextSetFillColorWithColor(context, [color CGColor]);
    CGContextFillRect(context, box);
    UIImage *painted = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return painted ?: picture;
}
UIImage *YTIcon(NSString *name) {
    if ([name length] == 0) {
        return nil;
    }
    UIImage *skinned = [YTSkin iconNamed:name dark:[YTTheme isDark]];
    if (skinned != nil) {
        return skinned;
    }
    NSString *full = [NSString stringWithFormat:@"%@%@",
                      name, [YTTheme isDark] ? @"_dark" : @"_light"];
    return YTImage(full);
}
UIImage *YTDarkIcon(NSString *name) {
    if ([name length] == 0) {
        return nil;
    }
    UIImage *skinned = [YTSkin iconNamed:name dark:YES];
    if (skinned != nil) {
        return skinned;
    }
    return YTImage([name stringByAppendingString:@"_dark"]);
}
#pragma mark Размеры
NSInteger YTColumnsForWidth(CGFloat width) {
    NSInteger columns = (NSInteger)floor(width / YTCardWidth);
    if (width >= 800) {
        columns = (NSInteger)floor(width / 300.0);
    }
    if (columns < 1) { columns = 1; }
    if (columns > 3) { columns = 3; }
    return columns;
}
#pragma mark Текст
CGFloat YTTextHeight(NSString *text, UIFont *font, CGFloat width, NSInteger maxLines) {
    if ([text length] == 0 || font == nil || width <= 0) {
        return 0;
    }
    CGFloat line = [font lineHeight];
    CGFloat limit = maxLines > 0 ? line * maxLines + 1 : 100000;
    CGSize size = [text sizeWithFont:font
                   constrainedToSize:CGSizeMake(width, limit)
                       lineBreakMode:NSLineBreakByWordWrapping];
    if (maxLines > 0 && size.height > line * maxLines) {
        return line * maxLines;
    }
    if (!isfinite(size.height) || size.height < 0) {
        return 0;
    }
    return ceil(size.height);
}
NSString *YTClampText(NSString *text, NSUInteger limit) {
    if ([text length] <= limit) {
        return text;
    }
    NSRange whole = [text rangeOfComposedCharacterSequenceAtIndex:limit];
    return [[text substringToIndex:whole.location] stringByAppendingString:@"…"];
}
@interface YTSafeLabel : UILabel
@end
@implementation YTSafeLabel
- (void)setText:(NSString *)text {
    [super setText:YTSafeText(text)];
}
@end
UILabel *YTLabel(UIFont *font, UIColor *color, NSInteger lines) {
    UILabel *label = [[YTSafeLabel alloc] initWithFrame:CGRectZero];
    [label setFont:font];
    [label setTextColor:color];
    [label setBackgroundColor:[UIColor clearColor]];
    [label setNumberOfLines:lines];
    [label setLineBreakMode:lines == 1 ? NSLineBreakByTruncatingTail
                                       : NSLineBreakByWordWrapping];
    [label setUserInteractionEnabled:NO];
    return label;
}
#pragma mark Общие виды
@implementation YTBadgeLabel
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _padding = UIEdgeInsetsMake(2, 6, 2, 6);
        [self setFont:YTFontMedium(12)];
        [self setTextColor:[UIColor whiteColor]];
        [self setBackgroundColor:[UIColor clearColor]];
        [self setTextAlignment:NSTextAlignmentCenter];
        [self setUserInteractionEnabled:NO];
    }
    return self;
}
- (void)setText:(NSString *)text {
    [super setText:YTSafeText(text)];
}
- (CGSize)badgeSize {
    NSString *text = [self text];
    if ([text length] == 0) {
        return CGSizeZero;
    }
    CGSize size = [text sizeWithFont:[self font]];
    return CGSizeMake(ceil(size.width) + _padding.left + _padding.right,
                      ceil(size.height) + _padding.top + _padding.bottom);
}
- (void)drawRect:(CGRect)rect {
    if ([[self text] length] == 0) {
        return;
    }
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [[YTTheme badge] CGColor]);
    CGFloat radius = 4;
    CGRect box = [self bounds];
    if (box.size.width <= _padding.left + _padding.right ||
        box.size.height <= _padding.top + _padding.bottom) {
        return;
    }
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, CGRectGetMinX(box) + radius, CGRectGetMinY(box));
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMaxY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMaxY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMinY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMinY(box), radius);
    CGContextClosePath(context);
    CGContextFillPath(context);
    [super drawTextInRect:UIEdgeInsetsInsetRect(box, _padding)];
}
@end
@implementation YTPillView
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _cornerRadius = YTChipRadius;
        _fillColor = [YTTheme surface];
        [self setBackgroundColor:[UIColor clearColor]];
        [self setOpaque:NO];
        [self setContentMode:UIViewContentModeRedraw];
        [self setUserInteractionEnabled:NO];
    }
    return self;
}
- (void)setFillColor:(UIColor *)fillColor {
    _fillColor = fillColor;
    [self setNeedsDisplay];
}
- (void)setCornerRadius:(CGFloat)cornerRadius {
    _cornerRadius = cornerRadius;
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect box = [self bounds];
    CGFloat radius = MIN(_cornerRadius, MIN(box.size.width, box.size.height) / 2);
    UIColor *fill = _fillColor ?: [YTTheme surface];
    BOOL pressed = [fill isEqual:[YTTheme primaryActionBackground]]
                || [fill isEqual:[YTTheme primaryText]];
    BOOL translucent = CGColorGetAlpha([fill CGColor]) < 0.99;
    if (!translucent && [YTSkin drawRaisedInRect:box radius:radius dark:pressed]) {
        return;
    }
    CGContextSetFillColorWithColor(context, [fill CGColor]);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, CGRectGetMinX(box) + radius, CGRectGetMinY(box));
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMaxY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMaxY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMaxY(box),
                           CGRectGetMinX(box), CGRectGetMinY(box), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(box), CGRectGetMinY(box),
                           CGRectGetMaxX(box), CGRectGetMinY(box), radius);
    CGContextClosePath(context);
    CGContextFillPath(context);
}
@end
