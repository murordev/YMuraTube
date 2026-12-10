#import "YTSimpleScreens.h"

#import "YTStrings.h"

#import <QuartzCore/QuartzCore.h>

#import "YTAuth.h"
#import "YTWebAuth.h"
#import "YTPoToken.h"
#import "YTMetrics.h"
#import "YTSettings.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTLog.h"

/**
 * Числа — из Settings.xaml, один в один.
 *
 *     содержимое     Padding="0,12,0,82"
 *     заголовок      «Настройки» 22 SemiBold, Margin="18,0,18,22"
 *     раздел         17 Bold, Margin="18,22,18,10"
 *     строка         Height="52", Margin="18,0,18,0";
 *                    значок 23×23, подпись 16 с отступом 18 от значка,
 *                    значение 13 secondary справа, стрелка 14 при 0.6
 *     строка-тумблер Height="62"; подпись 16, пояснение 12 secondary
 *                    с отступом 2 сверху; дорожка 46×26 со скруглением 13,
 *                    кружок 20 с отступом 3, сдвиг во включённом 20
 *     лист выбора    Margin="10,0,10,10", скругление 15, фон AppDividerBrush;
 *                    полоса захвата 34 с ручкой 38×4, заголовок 15 SemiBold
 *                    с отступом 12 снизу, строка 42, текст 14
 */
static const CGFloat YTSetSide = 18;
static const CGFloat YTSetRow = 52;
static const CGFloat YTSetToggleRow = 62;
static const CGFloat YTSetIcon = 23;
static const CGFloat YTSetChevron = 14;
static const CGFloat YTSetTrackWidth = 46;
static const CGFloat YTSetTrackHeight = 26;
static const CGFloat YTSetKnob = 20;
static const CGFloat YTSetKnobInset = 3;
static const CGFloat YTSetSectionTop = 22;
static const CGFloat YTSetSectionBottom = 10;

static const CGFloat YTSheetSide = 10;
static const CGFloat YTSheetRadius = 15;
static const CGFloat YTSheetGrip = 34;
static const CGFloat YTSheetOption = 42;


#pragma mark - Строка настроек

/**
 * Одна строка. Все три вида — переход, значение и тумблер — это один класс
 * с разным набором видимых частей: в оригинале они тоже отличаются только
 * содержимым `Grid` внутри одинаковой кнопки.
 */
@interface YTSettingsRow : YTTappableView

- (void)setIconName:(NSString *)name;
- (void)setLabelText:(NSString *)text;
- (void)setHintText:(NSString *)text;
- (void)setValueText:(NSString *)text;

/** Тумблер вместо значения со стрелкой. */
- (void)useToggle;
- (void)setToggleOn:(BOOL)on;
- (void)setDisabled:(BOOL)disabled;
- (void)setLinkColor:(BOOL)isLink fullColorIcon:(BOOL)fullColor;

- (CGFloat)preferredHeight;
- (CGFloat)preferredHeightForWidth:(CGFloat)width;
- (void)applyTheme;

@end

@implementation YTSettingsRow {
    NSString *_iconName;

    UIImageView *_icon;
    UILabel *_label;
    UILabel *_hint;
    UILabel *_value;
    UIImageView *_chevron;

    UIView *_track;
    UIView *_knob;

    BOOL _showsToggle;
    BOOL _toggleOn;
    BOOL _disabled;
    BOOL _isLink;
    BOOL _fullColorIcon;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];

    if (self == nil) {
        return nil;
    }

    [self setHighlights:YES];

    _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_icon setContentMode:UIViewContentModeScaleAspectFit];
    [self addSubview:_icon];

    _label = YTLabel(YTFontRegular(16), [YTTheme primaryText], 1);
    [self addSubview:_label];

    /**
     * Пояснение больше не обрезается.
     *
     * Прежде оно было в одну строку и ровно там, где важнее всего,
     * кончалось многоточием: у «Способа воспроизведения» из трёх строк
     * читалась одна. Теперь строк сколько нужно, а высота строки
     * считается по тексту.
     */
    _hint = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 0);
    [self addSubview:_hint];

    // Значение тоже в две строки: «Язык устройства, можно автодубляж»
    // в одну не помещается ни на одном телефоне.
    _value = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 2);
    [_value setTextAlignment:NSTextAlignmentRight];
    [self addSubview:_value];

    _chevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_chevron setContentMode:UIViewContentModeScaleAspectFit];
    [_chevron setAlpha:0.6];
    [self addSubview:_chevron];

    _track = [[UIView alloc] initWithFrame:CGRectZero];
    [[_track layer] setCornerRadius:YTSetTrackHeight / 2];
    [_track setHidden:YES];
    [self addSubview:_track];

    _knob = [[UIView alloc] initWithFrame:CGRectZero];
    [[_knob layer] setCornerRadius:YTSetKnob / 2];
    [_knob setHidden:YES];
    [self addSubview:_knob];

    return self;
}

- (BOOL)hasHint {
    return [[_hint text] length] > 0;
}

- (BOOL)hasValue {
    return [[_value text] length] > 0;
}

- (CGFloat)preferredHeight {
    return [self preferredHeightForWidth:[self bounds].size.width];
}

/**
 * Высота — по тексту, а не по одной из двух заготовок.
 *
 * Ширину приходится передавать: раскладка страницы знает её раньше,
 * чем строка получает свой прямоугольник, а без ширины перенос
 * не посчитать.
 */
- (CGFloat)preferredHeightForWidth:(CGFloat)width {
    if (![self hasHint]) {
        return YTSetRow;
    }

    CGFloat text = [self textWidthFor:width];

    if (text <= 0) {
        return YTSetToggleRow;
    }

    CGFloat label = YTTextHeight([_label text], [_label font], text, 1);
    CGFloat hint = YTTextHeight([_hint text], [_hint font], text, 0);

    return MAX(YTSetToggleRow, label + 2 + hint + 20);
}

/**
 * Сколько места остаётся подписи: то же вычитание, что и в раскладке.
 *
 * Считается дважды — при измерении и при расстановке, — и разойтись
 * им нельзя: разошлись бы, и высота не совпала бы с тем, что нарисовано.
 */
- (CGFloat)textWidthFor:(CGFloat)width {
    CGFloat textLeft = YTSetSide + YTSetIcon + YTSetSide;
    CGFloat right = width - YTSetSide;

    if (_showsToggle) {
        right = right - YTSetTrackWidth - 12;
    } else if ([self hasValue]) {
        right = right - YTSetChevron - 6 - [self valueWidthFor:width] - 8;
    }

    return MAX((CGFloat)0, right - textLeft);
}

/**
 * Ширина колонки значения.
 *
 * В разметке у неё `MaxWidth="110"`, и для «720p» этого довольно.
 * Для «Спрашивать каждый раз» — нет, поэтому потолок поднят до трети
 * ширины строки: значение переносится на вторую строку, а подпись
 * слева всё ещё остаётся читаемой.
 */
- (CGFloat)valueWidthFor:(CGFloat)width {
    CGFloat textLeft = YTSetSide + YTSetIcon + YTSetSide;
    CGFloat right = width - YTSetSide;
    CGFloat room = (right - YTSetChevron - 6) - textLeft - 8;

    return MAX((CGFloat)0, MIN(MAX((CGFloat)110, floor(width / 3)), room));
}

- (void)setIconName:(NSString *)name {
    _iconName = [name copy];

    [_icon setImage:[name hasPrefix:@"ytm_"] ? YTImage(name) : YTIcon(name)];
}

- (void)setLabelText:(NSString *)text {
    [_label setText:text];
}

- (void)setHintText:(NSString *)text {
    [_hint setText:text];
    [_hint setHidden:[text length] == 0];

    [self setNeedsLayout];
}

- (void)setValueText:(NSString *)text {
    [_value setText:text];
    [_chevron setHidden:_showsToggle || _disabled || [text length] == 0];

    [self setNeedsLayout];
}

- (void)setDisabled:(BOOL)disabled {
    _disabled = disabled;
    [self setUserInteractionEnabled:!disabled];
    [self setHighlights:!disabled];
    [_chevron setHidden:_showsToggle || _disabled || [[_value text] length] == 0];
    [self applyTheme];
    [self setNeedsLayout];
}

- (void)setLinkColor:(BOOL)isLink fullColorIcon:(BOOL)fullColor {
    _isLink = isLink;
    _fullColorIcon = fullColor;
    [self applyTheme];
}

- (void)useToggle {
    _showsToggle = YES;

    [_track setHidden:NO];
    [_knob setHidden:NO];
    [_chevron setHidden:YES];

    [self setNeedsLayout];
}

- (void)setToggleOn:(BOOL)on {
    _toggleOn = on;

    [self applyTheme];
    [self setNeedsLayout];
}

- (void)applyTheme {
    UIImage *rawIcon = [_iconName hasPrefix:@"ytm_"]
        ? YTImage(_iconName)
        : YTIcon(_iconName);

    if (_disabled) {
        [_icon setImage:YTTintedImage(rawIcon, [YTTheme mutedText])];
    } else if (_fullColorIcon) {
        [_icon setImage:rawIcon];
    } else if ([_iconName hasPrefix:@"ytm_"]) {
        [_icon setImage:YTTintedImage(rawIcon, [YTTheme primaryText])];
    } else {
        [_icon setImage:rawIcon];
    }

    UIImage *chev = YTImage(@"ytm_chevron_right");
    [_chevron setImage:(chev != nil)
        ? YTTintedImage(chev, [YTTheme secondaryText])
        : YTIcon(@"pl_skip")];
    [_chevron setHidden:_showsToggle || _disabled || [[_value text] length] == 0];

    if ([YTSkin isClassic]) {
        [self setBackgroundColor:[YTTheme surface]];
    } else {
        [self setBackgroundColor:[UIColor clearColor]];
    }

    [_label setTextColor:_disabled ? [YTTheme mutedText]
                                   : (_isLink ? [YTTheme accentBlue] : [YTTheme primaryText])];
    [_hint setTextColor:_disabled ? [YTTheme mutedText] : [YTTheme secondaryText]];
    [_value setTextColor:_disabled ? [YTTheme mutedText] : [YTTheme secondaryText]];

    /**
     * Цвета дорожки — из `UpdateChannelIconsToggleVisual`: включённая
     * красится в `AppPrimaryTextBrush`, выключенная — в `AppMutedTextBrush`.
     * Кружок всегда `ToggleKnobBrush`, то есть цвет, обратный основному
     * тексту: на белой дорожке тёмный, на тёмной белый.
     */
    [_track setBackgroundColor:_toggleOn ? [YTTheme primaryText] : [YTTheme mutedText]];
    [_knob setBackgroundColor:[YTTheme isDark] ? YTColor(0x202124) : [UIColor whiteColor]];
}

- (void)layoutSubviews {
    CGRect box = [self bounds];
    CGFloat middle = box.size.height / 2;

    [_icon setFrame:CGRectMake(YTSetSide, middle - YTSetIcon / 2, YTSetIcon, YTSetIcon)];

    CGFloat textLeft = YTSetSide + YTSetIcon + YTSetSide;
    CGFloat right = box.size.width - YTSetSide;

    if (_showsToggle) {
        CGFloat trackLeft = right - YTSetTrackWidth;

        [_track setFrame:CGRectMake(trackLeft, middle - YTSetTrackHeight / 2,
                                    YTSetTrackWidth, YTSetTrackHeight)];

        // Сдвиг включённого кружка — `OnOffset = 20` из Settings.xaml.cs.
        CGFloat offset = _toggleOn ? YTSetKnob : 0;

        [_knob setFrame:CGRectMake(trackLeft + YTSetKnobInset + offset,
                                   middle - YTSetKnob / 2, YTSetKnob, YTSetKnob)];

        // `Margin="18,0,12,0"` у текста в строке с тумблером.
        right = trackLeft - 12;
    } else if ([self hasValue]) {
        CGFloat rightEdge = right;
        if (!_disabled) {
            [_chevron setFrame:CGRectMake(right - YTSetChevron, middle - YTSetChevron / 2,
                                          YTSetChevron, YTSetChevron)];
            rightEdge = right - YTSetChevron - 6;
        }

        CGFloat valueWidth = [self valueWidthFor:box.size.width];
        CGFloat valueHeight = YTTextHeight([_value text], [_value font], valueWidth, 2);

        [_value setFrame:CGRectMake(rightEdge - valueWidth,
                                    middle - valueHeight / 2, valueWidth, valueHeight)];

        right = rightEdge - valueWidth - 8;
    }

    CGFloat width = MAX((CGFloat)0, right - textLeft);

    if ([self hasHint]) {
        // Подпись и пояснение — стопкой по центру, отступ между ними 2.
        CGFloat label = YTTextHeight([_label text], [_label font], width, 1);
        CGFloat hint = YTTextHeight([_hint text], [_hint font], width, 0);
        CGFloat top = middle - (label + 2 + hint) / 2;

        [_label setFrame:CGRectMake(textLeft, top, width, label)];
        [_hint setFrame:CGRectMake(textLeft, top + label + 2, width, hint)];
    } else {
        CGFloat lh = ceil([[_label font] lineHeight]);
        [_label setFrame:CGRectMake(textLeft, floor(middle - lh / 2), width, lh)];
        [_hint setFrame:CGRectZero];
    }
}

@end


#pragma mark - Лист выбора

/**
 * Выдвижной лист с вариантами — порт `ThemeBottomSheetPanel` и его близнецов
 * (язык, качество, качество превью). В оригинале это четыре одинаковых
 * `Border` с разной начинкой; здесь один класс, которому передают заголовок
 * и список.
 */
@interface YTChoiceSheet : UIView

- (void)showInView:(UIView *)host
             title:(NSString *)title
           options:(NSArray *)titles
          selected:(NSInteger)selected
            picked:(void (^)(NSInteger index))picked;

- (void)showInView:(UIView *)host
             title:(NSString *)title
           options:(NSArray *)titles
             hints:(NSArray *)hints
          selected:(NSInteger)selected
            picked:(void (^)(NSInteger index))picked;

- (void)showSimpleDialogInView:(UIView *)host
                         title:(NSString *)title
                       message:(NSString *)message
                   buttonTitle:(NSString *)buttonTitle
                        action:(dispatch_block_t)action;

@end

@implementation YTChoiceSheet {
    UIView *_backdrop;
    UIView *_panel;
    UIView *_grip;
    UILabel *_title;

    /**
     * Строки лежат в прокручиваемом виде, а не прямо в панели.
     *
     * Раньше они лежали в самой панели, а та обрезала всё, что не влезло:
     * языков восемь десятков, помещалась дюжина, и до остальных было
     * не добраться никак. Список в оригинале тоже прокручивается —
     * там это `ScrollViewer` внутри листа.
     */
    UIScrollView *_list;

    NSMutableArray *_rows;

    /** Высота каждой строки: с пояснением она своя у каждой. */
    NSMutableArray *_rowHeights;

    void (^_picked)(NSInteger index);
    CGFloat _panelHeight;

    /** Пока лист тянут вниз пальцем, раскладка его не двигает. */
    BOOL _dragging;
    CGRect _place;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];

    if (self == nil) {
        return nil;
    }

    _rows = [NSMutableArray array];
    _rowHeights = [NSMutableArray array];

    _backdrop = [[UIView alloc] initWithFrame:CGRectZero];
    [_backdrop setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.4]];
    [self addSubview:_backdrop];

    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];

    [_backdrop addGestureRecognizer:tap];

    _panel = [[UIView alloc] initWithFrame:CGRectZero];
    [[_panel layer] setCornerRadius:YTSheetRadius];
    [_panel setClipsToBounds:YES];
    [self addSubview:_panel];

    _grip = [[UIView alloc] initWithFrame:CGRectZero];
    [_grip setBackgroundColor:[UIColor grayColor]];
    [[_grip layer] setCornerRadius:2];
    [_panel addSubview:_grip];

    _title = YTLabel(YTFontSemiBold(15), [YTTheme primaryText], 1);
    [_panel addSubview:_title];

    _list = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_list setShowsVerticalScrollIndicator:NO];
    [_panel addSubview:_list];

    /**
     * Свайп вниз закрывает лист — так же, как панель настроек у плеера.
     *
     * Тянуть можно за полосу захвата всегда, а за сам список — только
     * когда он домотан доверху: иначе жест закрытия отбирал бы прокрутку
     * у списка, до конца которого ещё листать и листать.
     */
    UIPanGestureRecognizer *drag =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];

    [_panel addGestureRecognizer:drag];

    return self;
}

- (void)dragged:(UIPanGestureRecognizer *)gesture {
    CGFloat shift = [gesture translationInView:self].y;

    if ([gesture state] == UIGestureRecognizerStateBegan) {
        CGFloat where = [gesture locationInView:_panel].y;

        _dragging = (where <= YTSheetGrip) || ([_list contentOffset].y <= 0);
    }

    if (!_dragging) {
        return;
    }

    // Вверх лист не тянется: он и так у края.
    if (shift < 0) {
        shift = 0;
    }

    CGRect moved = _place;

    moved.origin.y += shift;

    [_panel setFrame:moved];

    if ([gesture state] != UIGestureRecognizerStateEnded &&
        [gesture state] != UIGestureRecognizerStateCancelled) {
        return;
    }

    _dragging = NO;

    // Протянули больше трети высоты — закрываем; иначе лист встаёт назад.
    if (shift > _panelHeight / 3) {
        [self dismiss];

        return;
    }

    [UIView animateWithDuration:0.18 animations:^{
        [_panel setFrame:_place];
    }];
}

- (void)showInView:(UIView *)host
             title:(NSString *)title
           options:(NSArray *)titles
          selected:(NSInteger)selected
            picked:(void (^)(NSInteger index))picked {
    [self showInView:host title:title options:titles hints:nil
            selected:selected picked:picked];
}

- (void)showInView:(UIView *)host
             title:(NSString *)title
           options:(NSArray *)titles
             hints:(NSArray *)hints
          selected:(NSInteger)selected
            picked:(void (^)(NSInteger index))picked {
    _picked = [picked copy];

    [_panel setBackgroundColor:[YTTheme divider]];
    [_title setTextColor:[YTTheme primaryText]];
    [_title setText:title];

    for (UIView *row in _rows) {
        [row removeFromSuperview];
    }

    [_rows removeAllObjects];
    [_rowHeights removeAllObjects];

    // Ширина строки известна заранее: лист прижат к краям с полем.
    CGFloat rowWidth = [host bounds].size.width - YTSheetSide * 2 - 32 - 30;

    for (NSUInteger i = 0; i < [titles count]; i++) {
        YTTappableView *row = [[YTTappableView alloc] initWithFrame:CGRectZero];

        [row setHighlights:YES];

        UILabel *text = YTLabel(YTFontRegular(14), [YTTheme primaryText], 0);

        [text setText:[titles objectAtIndex:i]];
        [row addSubview:text];

        /**
         * Пояснение под вариантом — там, где оно и нужно.
         *
         * Выбирать «Язык устройства» и «Язык устройства, можно
         * автодубляж» по одним названиям пришлось бы наугад: разница
         * между ними в одном слове, и слово это не в названии.
         */
        NSString *hint = ([hints count] > i) ? [hints objectAtIndex:i] : nil;

        UILabel *note = nil;

        if ([hint length] > 0) {
            note = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 0);

            [note setText:hint];
            [row addSubview:note];
        }

        CGFloat titleHeight = YTTextHeight([text text], [text font], rowWidth, 0);
        CGFloat noteHeight = (note != nil)
            ? YTTextHeight(hint, [note font], rowWidth, 0) : 0;

        [_rowHeights addObject:[NSNumber numberWithFloat:
            MAX(YTSheetOption, titleHeight + (noteHeight > 0 ? noteHeight + 2 : 0) + 16)]];

        // `FontIcon Glyph=""` — галочка; в наборе Roboto ей
        // соответствует обычный знак ✓ того же размера 18.
        UILabel *check = YTLabel(YTFontRegular(18), [YTTheme primaryText], 1);

        [check setText:@"✓"];
        [check setTextAlignment:NSTextAlignmentRight];
        [check setHidden:(NSInteger)i != selected];
        [row addSubview:check];


        __weak YTChoiceSheet *weakSelf = self;
        NSInteger index = (NSInteger)i;

        [row setOnTap:^{
            YTChoiceSheet *sheet = weakSelf;

            if (sheet == nil) {
                return;
            }

            void (^chosen)(NSInteger) = sheet->_picked;

            [sheet dismiss];

            if (chosen != nil) {
                chosen(index);
            }
        }];

        [_list addSubview:row];
        [_rows addObject:row];
    }

    /**
     * Высота листа в оригинале задана числом на каждый вид (230 у темы,
     * 430 у языка). Здесь она считается по числу строк и ограничена
     * сверху: языков восемь десятков, и лист во весь экран был бы
     * не листом, а страницей.
     */
    CGFloat stack = 0;

    for (NSNumber *height in _rowHeights) {
        stack += [height floatValue] + 2;
    }

    CGFloat content = YTSheetGrip + 20 + 12 + stack + 16;
    CGFloat limit = [host bounds].size.height * 0.7;

    _panelHeight = MIN(content, limit);

    [self setFrame:[host bounds]];
    [host addSubview:self];

    [self layoutIfNeeded];

    // Лист выезжает снизу — как `AnimateThemeBottomSheet` в оригинале.
    CGRect target = [_panel frame];
    CGRect start = target;

    start.origin.y = [self bounds].size.height;

    [_panel setFrame:start];
    [_backdrop setAlpha:0];

    [UIView animateWithDuration:0.22 animations:^{
        [_panel setFrame:target];
        [_backdrop setAlpha:1];
    }];
}

- (void)dismiss {
    CGRect gone = [_panel frame];

    gone.origin.y = [self bounds].size.height;

    [UIView animateWithDuration:0.18 animations:^{
        [_panel setFrame:gone];
        [_backdrop setAlpha:0];
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
    }];
}

- (void)layoutSubviews {
    CGRect box = [self bounds];

    [_backdrop setFrame:box];

    CGFloat width = box.size.width - YTSheetSide * 2;

    _place = CGRectMake(YTSheetSide, box.size.height - _panelHeight - YTSheetSide,
                        width, _panelHeight);

    // Пока лист тянут пальцем, место ему задаёт палец, а не раскладка.
    if (!_dragging) {
        [_panel setFrame:_place];
    }

    [_grip setFrame:CGRectMake((width - 38) / 2, YTSheetGrip / 2 - 2, 38, 4)];

    // `Margin="16,0,16,16"` у начинки листа.
    [_title setFrame:CGRectMake(16, YTSheetGrip, width - 32, 20)];

    CGFloat top = YTSheetGrip + 20 + 12;

    // Список занимает всё, что осталось под заголовком, и прокручивается.
    [_list setFrame:CGRectMake(0, top, width, MAX((CGFloat)0, _panelHeight - top - 16))];

    CGFloat stack = 0;

    for (NSNumber *height in _rowHeights) {
        stack += [height floatValue] + 2;
    }

    [_list setContentSize:CGSizeMake(width, stack)];

    CGFloat placed = 0;
    CGFloat textWidth = width - 32 - 30;

    for (NSUInteger i = 0; i < [_rows count]; i++) {
        UIView *row = [_rows objectAtIndex:i];
        CGFloat height = ([_rowHeights count] > i)
            ? [[_rowHeights objectAtIndex:i] floatValue] : YTSheetOption;

        [row setFrame:CGRectMake(16, placed, width - 32, height)];

        placed += height + 2;

        NSArray *parts = [row subviews];

        if ([parts count] == 2) {
            [[parts objectAtIndex:0] setFrame:CGRectMake(0, 0, textWidth, height)];
            [[parts objectAtIndex:1] setFrame:CGRectMake(width - 32 - 24, 0, 24, height)];

            continue;
        }

        if ([parts count] == 3) {
            UILabel *text = [parts objectAtIndex:0];
            UILabel *note = [parts objectAtIndex:1];

            CGFloat titleHeight = YTTextHeight([text text], [text font], textWidth, 0);
            CGFloat noteHeight = YTTextHeight([note text], [note font], textWidth, 0);
            CGFloat inset = (height - titleHeight - 2 - noteHeight) / 2;

            [text setFrame:CGRectMake(0, inset, textWidth, titleHeight)];
            [note setFrame:CGRectMake(0, inset + titleHeight + 2, textWidth, noteHeight)];

            [[parts objectAtIndex:2] setFrame:
                CGRectMake(width - 32 - 24, 0, 24, height)];
        }
    }
}

- (void)showSimpleDialogInView:(UIView *)host
                         title:(NSString *)title
                       message:(NSString *)message
                   buttonTitle:(NSString *)buttonTitle
                        action:(dispatch_block_t)action {
    @synchronized (host) {
        for (UIView *sub in [host subviews]) {
            if ([sub isKindOfClass:[YTChoiceSheet class]]) {
                [sub removeFromSuperview];
            }
        }
    }

    [self setFrame:[host bounds]];
    [host addSubview:self];

    [_grip setHidden:YES];
    [_title setText:title];
    [_title setTextAlignment:NSTextAlignmentCenter];
    [_title setTextColor:[UIColor whiteColor]];

    [_list setHidden:YES];

    [_panel setBackgroundColor:YTColor(0x212121)];
    [[_panel layer] setCornerRadius:14];
    [_panel setClipsToBounds:YES];

    UILabel *msgLabel = YTLabel(YTFontRegular(14), [UIColor colorWithWhite:0.85 alpha:1.0], 0);
    [msgLabel setTextAlignment:NSTextAlignmentCenter];
    [msgLabel setText:message];
    [_panel addSubview:msgLabel];

    __weak YTChoiceSheet *weakSelf = self;
    YTTappableView *btn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [[btn layer] setCornerRadius:8];
    [btn setBackgroundColor:[UIColor whiteColor]];
    [btn setHighlights:YES];
    [btn setOnTap:^{
        if (action != nil) {
            action();
        }
        [weakSelf dismiss];
    }];
    [_panel addSubview:btn];

    UILabel *btnLbl = YTLabel(YTFontSemiBold(15), [UIColor blackColor], 1);
    [btnLbl setText:buttonTitle];
    [btnLbl setTextAlignment:NSTextAlignmentCenter];
    [btn addSubview:btnLbl];

    CGRect box = [host bounds];
    CGFloat width = 290;
    CGFloat pad = 24;
    CGFloat msgH = YTTextHeight(message, [msgLabel font], width - pad * 2, 0);
    CGFloat panelH = 20 + 24 + 16 + msgH + 24 + 44 + 20;

    _panelHeight = panelH;
    _place = CGRectMake(floor((box.size.width - width) / 2.0),
                        floor((box.size.height - _panelHeight) / 2.0),
                        width, _panelHeight);

    [_panel setFrame:_place];
    [_backdrop setAlpha:0];

    [_title setFrame:CGRectMake(pad, 20, width - pad * 2, 24)];
    [msgLabel setFrame:CGRectMake(pad, 20 + 24 + 16, width - pad * 2, msgH)];
    [btn setFrame:CGRectMake(pad, 20 + 24 + 16 + msgH + 24, width - pad * 2, 44)];
    [btnLbl setFrame:CGRectMake(0, 0, width - pad * 2, 44)];

    [UIView animateWithDuration:0.2 animations:^{
        [_backdrop setAlpha:1.0];
    }];
}

@end


#pragma mark - Экран

@interface YTSettingsViewController () <UIAlertViewDelegate>
@end

@implementation YTSettingsViewController {
    UIView *_bar;
    UIButton *_back;

    UIScrollView *_page;
    UILabel *_pageTitle;

    NSMutableArray *_pieces;

    UILabel *_accountSection;
    YTSettingsRow *_poToken;

    /** Поглядывает за состоянием, пока страница открыта. */
    NSTimer *_watch;
    YTSettingsRow *_webLogin;
    YTSettingsRow *_logout;
    YTSettingsRow *_interfaceLanguage;
    YTSettingsRow *_language;
    YTSettingsRow *_theme;
    YTSettingsRow *_delivery;
    YTSettingsRow *_about;

    /** 1 = выход из веб-сеанса Google, 2 = выход из TV OAuth. */
    NSInteger _pendingSignOutTarget;
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    if (orientation == UIInterfaceOrientationPortraitUpsideDown) {
        return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad;
    }

    return YES;
}

- (UILabel *)sectionTitled:(NSString *)title {
    UILabel *label = YTLabel(YTFontBold(17), [YTTheme primaryText], 1);

    [label setText:title];
    [_page addSubview:label];
    [_pieces addObject:label];

    return label;
}

- (YTSettingsRow *)rowWithIcon:(NSString *)icon
                         label:(NSString *)label
                        action:(dispatch_block_t)action {
    YTSettingsRow *row = [[YTSettingsRow alloc] initWithFrame:CGRectZero];

    [row setIconName:icon];
    [row setLabelText:label];
    [row setOnTap:action];

    [_page addSubview:row];
    [_pieces addObject:row];

    return row;
}

- (void)loadView {
    YTUseFullScreenLayout(self);

    [super loadView];

    _pieces = [NSMutableArray array];

    [[self view] setBackgroundColor:[YTTheme background]];

    _bar = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_bar];

    _back = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_back titleLabel] setFont:YTFontRegular(24)];
    [_back setTitle:@"‹" forState:UIControlStateNormal];
    [_back addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];
    [_bar addSubview:_back];

    _page = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_page];

    _pageTitle = YTLabel(YTFontSemiBold(22), [YTTheme primaryText], 1);
    [_pageTitle setText:YTLoc(@"Настройки")];
    [_page addSubview:_pageTitle];

    [self buildRows];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refresh)
                                                 name:YTThemeChangedNotification
                                               object:nil];
}

- (void)buildRows {
    __weak YTSettingsViewController *weakSelf = self;

    /** Аккаунт. */
    _accountSection = [self sectionTitled:YTLoc(@"Аккаунт")];

    _webLogin = [self rowWithIcon:@"ytm_account" label:YTLoc(@"Аккаунт Google") action:^{
        [weakSelf toggleWebLogin];
    }];

    [_webLogin setHintText:@"Плейлисты, лайки, личная лента и защита от проверки «вы не робот»"];

    _logout = [self rowWithIcon:@"log_out" label:YTLoc(@"Выйти") action:^{
        [weakSelf signOut];
    }];

    /** Язык. */
    [self sectionTitled:YTLoc(@"Язык")];

    _interfaceLanguage = [self rowWithIcon:@"languages"
                                     label:YTLoc(@"Язык приложения")
                                    action:^{
        [weakSelf pickInterfaceLanguage];
    }];

    [_interfaceLanguage setHintText:YTLoc(@"Надписи на экранах")];

    _language = [self rowWithIcon:@"languages"
                            label:@"Язык YouTube Music"
                           action:^{
        [weakSelf pickLanguage];
    }];

    [_language setHintText:@"Названия разделов, чартов и рекомендаций"];

    /** Оформление. */
    [self sectionTitled:YTLoc(@"Оформление")];

    _theme = [self rowWithIcon:@"theme" label:YTLoc(@"Тема") action:nil];
    [_theme setDisabled:YES];
    [_theme setHintText:@"Выбор темы временно отключён — используется тёмная"];

    /** Воспроизведение. */
    [self sectionTitled:@"Воспроизведение"];

    _delivery = [self rowWithIcon:@"ytm_music_note" label:YTLoc(@"Способ воспроизведения")
                           action:^{
        [weakSelf pickDelivery];
    }];

    /** О программе. */
    [self sectionTitled:YTLoc(@"О программе")];

    _about = [self rowWithIcon:@"info" label:@"О YMuraTube" action:^{
        [YTNav push:[[YTAboutViewController alloc] init]];
    }];

    _poToken = [self rowWithIcon:@"info" label:YTLoc(@"PO-токен") action:^{
        [[YTPoToken shared] prepare];
    }];

    /** Разработчик. */
    [self sectionTitled:@"Разработчик"];

    YTSettingsRow *devRow = [self rowWithIcon:@"ytm_account"
                                        label:@"Разработчик: murordev"
                                       action:nil];
    [devRow setHighlights:NO];

    YTSettingsRow *tgRow = [self rowWithIcon:@"ytm_tg"
                                       label:@"TG: @murordev"
                                      action:^{
        [[UIApplication sharedApplication]
            openURL:[NSURL URLWithString:@"https://t.me/murordev"]];
    }];
    [tgRow setLinkColor:YES fullColorIcon:YES];

    YTSettingsRow *ghRow = [self rowWithIcon:@"ytm_github"
                                       label:@"GitHub"
                                      action:^{
        [[UIApplication sharedApplication]
            openURL:[NSURL URLWithString:@"https://github.com/murordev"]];
    }];
    [ghRow setLinkColor:YES fullColorIcon:YES];

    [self refresh];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)goBack {
    [YTNav pop];
}

#pragma mark Состояние

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];

    [self refreshLive];

    [_watch invalidate];

    _watch = [NSTimer scheduledTimerWithTimeInterval:1.0
                                              target:self
                                            selector:@selector(refreshLive)
                                            userInfo:nil
                                             repeats:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];

    [_watch invalidate];

    _watch = nil;
}

- (void)refreshLive {
    [_webLogin setValueText:[YTWebAuth isSignedIn] ? YTLoc(@"Выполнен") : YTLoc(@"Нет")];
    [_poToken setValueText:[[YTPoToken shared] isReady] ? YTLoc(@"Готов") : YTLoc(@"Нет")];
}

- (void)refresh {
    [[self view] setBackgroundColor:[YTTheme background]];
    [YTSkin paintBar:_bar];
    [_page setBackgroundColor:[YTTheme background]];

    [_back setTitleColor:[YTTheme barText] forState:UIControlStateNormal];
    [_pageTitle setTextColor:[YTTheme barText]];

    for (id piece in _pieces) {
        if ([piece isKindOfClass:[UILabel class]]) {
            [(UILabel *)piece setTextColor:[YTTheme primaryText]];
        } else {
            [(YTSettingsRow *)piece applyTheme];
        }
    }

    BOOL signedIn = [YTAuth isSignedIn];
    [_logout setHidden:!signedIn];
    [_accountSection setHidden:NO];

    [_webLogin setValueText:[YTWebAuth isSignedIn] ? YTLoc(@"Выполнен") : YTLoc(@"Нет")];
    [_poToken setValueText:[[YTPoToken shared] isReady] ? YTLoc(@"Готов") : YTLoc(@"Нет")];

    NSString *ver = [[[NSBundle mainBundle] infoDictionary]
        objectForKey:@"CFBundleShortVersionString"];
    [_about setValueText:ver ?: @"1.0.0"];

    [_language setValueText:[YTSettings languageTitle:[YTSettings language]]];
    [_interfaceLanguage setValueText:[self interfaceLanguageTitle]];
    [_theme setValueText:@"Тёмная"];

    [_delivery setValueText:[YTSettings deliveryTitle:[YTSettings delivery]]];
    [_delivery setHintText:[YTSettings deliveryHint:[YTSettings delivery]]];

    [[self view] setNeedsLayout];
}

#pragma mark Действия

- (void)askSignOutStepOneForTarget:(NSInteger)target {
    _pendingSignOutTarget = target;
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"Выход из учётной записи"
                                                    message:@"Вы точно хотите выйти из учётной записи?"
                                                   delegate:self
                                          cancelButtonTitle:@"Отмена"
                                          otherButtonTitles:@"Выйти", nil];
    [alert setTag:101];
    [alert show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if ([alertView tag] == 999) {
        if (buttonIndex == 1) {
            exit(0);
        }
        return;
    }

    if (buttonIndex != 1) {
        _pendingSignOutTarget = 0;
        return;
    }

    if ([alertView tag] == 101) {
        UIAlertView *confirm = [[UIAlertView alloc] initWithTitle:@"Подтверждение"
                                                          message:@"Это действие нельзя будет отменить."
                                                         delegate:self
                                                cancelButtonTitle:@"Отмена"
                                                otherButtonTitles:@"Выйти", nil];
        [confirm setTag:102];
        [confirm show];
        return;
    }

    if ([alertView tag] == 102) {
        if (_pendingSignOutTarget == 1) {
            [YTWebAuth signOut];
        } else if (_pendingSignOutTarget == 2) {
            [YTAuth signOut];
        }
        _pendingSignOutTarget = 0;
        [self refresh];
    }
}

- (void)signOut {
    [self askSignOutStepOneForTarget:2];
}

- (void)toggleWebLogin {
    if ([YTWebAuth isSignedIn]) {
        [self askSignOutStepOneForTarget:1];
        return;
    }

    __weak YTSettingsViewController *weakSelf = self;

    [YTNav push:[[YTChallengeViewController alloc] initForLoginWithDone:^{
        [weakSelf refresh];
    }]];
}

- (YTChoiceSheet *)sheet {
    return [[YTChoiceSheet alloc] initWithFrame:CGRectZero];
}

- (NSString *)interfaceLanguageTitle {
    NSString *chosen = [YTSettings interfaceLanguage];

    if ([chosen length] == 0) {
        return YTLoc(@"Как в системе");
    }

    for (NSDictionary *language in [YTStrings languages]) {
        if ([[language objectForKey:@"code"] isEqualToString:chosen]) {
            return [language objectForKey:@"title"];
        }
    }

    return chosen;
}

- (void)rebuild {
    for (id piece in _pieces) {
        [(UIView *)piece removeFromSuperview];
    }

    [_pieces removeAllObjects];

    [_pageTitle setText:YTLoc(@"Настройки")];

    [self buildRows];
    [[self view] setNeedsLayout];
}

- (void)pickInterfaceLanguage {
    NSArray *options = [YTStrings languages];

    NSMutableArray *titles = [NSMutableArray arrayWithObject:YTLoc(@"Как в системе")];
    NSMutableArray *codes = [NSMutableArray arrayWithObject:@""];

    for (NSDictionary *option in options) {
        [titles addObject:[option objectForKey:@"title"]];
        [codes addObject:[option objectForKey:@"code"]];
    }

    NSUInteger found = [codes indexOfObject:[YTSettings interfaceLanguage]];
    NSInteger selected = (found == NSNotFound) ? 0 : (NSInteger)found;

    [[self sheet] showInView:[self view]
                       title:YTLoc(@"Язык приложения")
                     options:titles
                    selected:selected
                      picked:^(NSInteger index) {
        [YTSettings setInterfaceLanguage:[codes objectAtIndex:index]];
        [YTStrings reset];
        [self rebuild];

        YTChoiceSheet *restartSheet = [[YTChoiceSheet alloc] initWithFrame:CGRectZero];
        [restartSheet showSimpleDialogInView:[self view]
                                       title:YTLoc(@"Смена языка")
                                     message:YTLoc(@"Для применения изменения языка требуется перезагрузка приложения.")
                                 buttonTitle:YTLoc(@"Перезагрузить")
                                      action:^{
            exit(0);
        }];
    }];
}

- (void)pickLanguage {
    NSArray *options = [YTSettings languageOptions];

    NSMutableArray *titles = [NSMutableArray arrayWithObject:YTLoc(@"Как в системе")];
    NSMutableArray *codes = [NSMutableArray arrayWithObject:@""];

    for (NSDictionary *option in options) {
        [titles addObject:[option objectForKey:@"title"]];
        [codes addObject:[option objectForKey:@"code"]];
    }

    NSUInteger found = [codes indexOfObject:[YTSettings language]];
    NSInteger selected = (found == NSNotFound) ? 0 : (NSInteger)found;

    [[self sheet] showInView:[self view]
                       title:@"Язык YouTube Music"
                     options:titles
                    selected:selected
                      picked:^(NSInteger index) {
        [YTSettings setLanguage:[codes objectAtIndex:index]];
        [self refresh];
    }];
}

- (void)pickDelivery {
    NSArray *ways = [YTSettings deliveryOptions];
    NSMutableArray *titles = [NSMutableArray array];

    for (NSNumber *way in ways) {
        [titles addObject:[YTSettings deliveryTitle:[way integerValue]]];
    }

    NSUInteger found = [ways indexOfObject:
        [NSNumber numberWithInteger:[YTSettings delivery]]];

    NSInteger selected = (found == NSNotFound) ? 0 : (NSInteger)found;

    [[self sheet] showInView:[self view]
                       title:YTLoc(@"Способ воспроизведения")
                     options:titles
                    selected:selected
                      picked:^(NSInteger index) {
        [YTSettings setDelivery:[[ways objectAtIndex:index] integerValue]];
        [self refresh];
    }];
}


#pragma mark Раскладка

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];

    CGRect box = [[self view] bounds];
    CGFloat top = YTStatusBarHeight();

    [_bar setFrame:CGRectMake(0, top, box.size.width, YTNavBarHeight)];
    [_back setFrame:CGRectMake(4, 8, 40, 40)];

    CGFloat contentTop = top + YTNavBarHeight;

    [_page setFrame:CGRectMake(0, contentTop, box.size.width,
                               box.size.height - contentTop)];

    CGFloat width = box.size.width;

    // `Padding="0,12,0,82"` у содержимого.
    CGFloat y = 12;

    [_pageTitle setFrame:CGRectMake(YTSetSide, y, width - YTSetSide * 2, 28)];

    y += 28 + YTSetSectionTop;

    BOOL first = YES;

    for (id piece in _pieces) {
        if ([piece isKindOfClass:[UILabel class]]) {
            UILabel *section = piece;

            if ([section isHidden]) {
                [section setFrame:CGRectZero];
                continue;
            }

            // У первого раздела верхнего отступа нет: `Margin="18,0,18,10"`.
            if (!first) {
                y += YTSetSectionTop;
            }

            [section setFrame:CGRectMake(YTSetSide, y, width - YTSetSide * 2, 22)];

            y += 22 + YTSetSectionBottom;
            first = NO;

            continue;
        }

        YTSettingsRow *row = piece;

        if ([row isHidden]) {
            continue;
        }

        CGFloat height = [row preferredHeightForWidth:width];

        [row setFrame:CGRectMake(0, y, width, height)];

        y += height;
    }

    [_page setContentSize:CGSizeMake(width, y + 82)];
}

@end
