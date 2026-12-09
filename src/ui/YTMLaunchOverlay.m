#import "YTMLaunchOverlay.h"

#import <QuartzCore/QuartzCore.h>

#import "YTMetrics.h"
#import "YTTheme.h"

@implementation YTMLaunchOverlay {
    UIImageView *_staticIcon;
    UIView *_stage;
    UIView *_disc;
    UIView *_ring;
    UIView *_barTrack;
    UIView *_barFill;
    CAShapeLayer *_triLayer;
}

+ (void)playInWindow:(UIWindow *)window {
    if (window == nil) {
        return;
    }
    YTMLaunchOverlay *overlay = [[YTMLaunchOverlay alloc] initWithFrame:[window bounds]];
    [overlay setAutoresizingMask:(UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight)];
    [window addSubview:overlay];
    [overlay startAnimation];
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    [self setBackgroundColor:YTColor(0x030303)];
    [self setUserInteractionEnabled:YES];

    CGFloat cx = floor(frame.size.width / 2.0);
    CGFloat cy = floor(frame.size.height / 2.0);
    CGFloat side = 110.0;

    _stage = [[UIView alloc] initWithFrame:CGRectMake(cx - 120, cy - 60, 240, 120)];
    [_stage setBackgroundColor:[UIColor clearColor]];
    [self addSubview:_stage];

    // Точная иконка запуска как на Default*.png — без скачка при переходе
    _staticIcon = [[UIImageView alloc] initWithFrame:CGRectMake(120 - side / 2.0, 60 - side / 2.0, side, side)];
    [_staticIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_staticIcon setImage:YTImage(@"ytm_launch_icon")];
    [_stage addSubview:_staticIcon];

    // Анимационная полоса прогресса (изначально скрыта внутри круга)
    _barTrack = [[UIView alloc] initWithFrame:CGRectMake(120 - 55, 60 - 5, 110, 10)];
    [_barTrack setBackgroundColor:YTColor(0x2E3036)];
    [[_barTrack layer] setCornerRadius:5];
    [_barTrack setAlpha:0];
    [_stage addSubview:_barTrack];

    _barFill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 10)];
    [_barFill setBackgroundColor:YTColor(0xFF0033)];
    [[_barFill layer] setCornerRadius:5];
    [_barTrack addSubview:_barFill];

    // Красный диск и белое кольцо
    _disc = [[UIView alloc] initWithFrame:CGRectMake(120 - side / 2.0, 60 - side / 2.0, side, side)];
    [_disc setBackgroundColor:YTColor(0xFF0033)];
    [[_disc layer] setCornerRadius:side / 2.0];
    [_disc setAlpha:0];
    [_stage addSubview:_disc];

    _ring = [[UIView alloc] initWithFrame:CGRectMake(120 - 30, 60 - 30, 60, 60)];
    [_ring setBackgroundColor:[UIColor clearColor]];
    [[_ring layer] setBorderColor:[[UIColor whiteColor] CGColor]];
    [[_ring layer] setBorderWidth:3.5];
    [[_ring layer] setCornerRadius:30];
    [_ring setAlpha:0];
    [_stage addSubview:_ring];

    // Треугольник Play поверх
    _triLayer = [CAShapeLayer layer];
    [_triLayer setFrame:CGRectMake(120 - 18, 60 - 18, 36, 36)];
    UIBezierPath *tri = [UIBezierPath bezierPath];
    [tri moveToPoint:CGPointMake(11, 7)];
    [tri addLineToPoint:CGPointMake(29, 18)];
    [tri addLineToPoint:CGPointMake(11, 29)];
    [tri closePath];
    [_triLayer setPath:[tri CGPath]];
    [_triLayer setFillColor:[[UIColor whiteColor] CGColor]];
    [_triLayer setOpacity:0];
    [[_stage layer] addSublayer:_triLayer];

    return self;
}

- (void)startAnimation {
    // Фаза 1 (0.08с): подменяем статичную иконку на векторные слои и сжимаем круг в полосу плеера
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [_disc setAlpha:1];
        [_ring setAlpha:1];
        [_triLayer setOpacity:1];
        [_staticIcon setAlpha:0];

        [UIView animateWithDuration:0.22
                              delay:0
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            [_disc setTransform:CGAffineTransformMakeScale(0.18, 0.08)];
            [_disc setAlpha:0];
            [_ring setTransform:CGAffineTransformMakeScale(0.25, 0.25)];
            [_ring setAlpha:0];

            [_barTrack setAlpha:1];
            [_barTrack setFrame:CGRectMake(58, 60 - 4, 148, 8)];
            [[_barTrack layer] setCornerRadius:4];
            [_barFill setFrame:CGRectMake(0, 0, 14, 8)];
            [[_barFill layer] setCornerRadius:4];
        } completion:^(BOOL finished) {
            // Фаза 2 (0.28с -> 0.65с): полоса заполняется (эффект YouTube Music launcher)
            [UIView animateWithDuration:0.36
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                [_barFill setFrame:CGRectMake(0, 0, 148, 8)];
            } completion:nil];
        }];

        // Треугольник Play уменьшается до 62% и сдвигается влево (x: 120 -> 38), затем обратно в центр
        CAKeyframeAnimation *posAnim = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        [posAnim setValues:@[@120.0, @38.0, @38.0, @120.0]];
        [posAnim setKeyTimes:@[@0.0, @0.24, @0.72, @0.92]];
        [posAnim setDuration:0.78];
        [posAnim setFillMode:kCAFillModeForwards];
        [posAnim setRemovedOnCompletion:NO];
        [_triLayer addAnimation:posAnim forKey:@"triPos"];

        CAKeyframeAnimation *scaleAnim = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        [scaleAnim setValues:@[@1.0, @0.62, @0.62, @1.0]];
        [scaleAnim setKeyTimes:@[@0.0, @0.22, @0.72, @0.92]];
        [scaleAnim setDuration:0.78];
        [scaleAnim setFillMode:kCAFillModeForwards];
        [scaleAnim setRemovedOnCompletion:NO];
        [_triLayer addAnimation:scaleAnim forKey:@"triScale"];

        // Фаза 3 (0.58с): полоса схлопывается обратно в красный круг логотипа
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.54 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.22
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                [_barTrack setFrame:CGRectMake(120 - 10, 60 - 4, 20, 8)];
                [_barTrack setAlpha:0];
                [_disc setTransform:CGAffineTransformIdentity];
                [_disc setAlpha:1];
                [_ring setTransform:CGAffineTransformIdentity];
                [_ring setAlpha:1];
            } completion:^(BOOL done) {
                // Фаза 4 (0.85с): плавное растворение в главный экран
                [UIView animateWithDuration:0.24
                                      delay:0.06
                                    options:UIViewAnimationOptionCurveEaseIn
                                 animations:^{
                    [self setAlpha:0];
                    [_stage setTransform:CGAffineTransformMakeScale(1.08, 1.08)];
                } completion:^(BOOL finished2) {
                    [self removeFromSuperview];
                }];
            }];
        });
    });
}

@end
