#import "YTHomeView.h"
#import "YTStrings.h"
#import "YTApi.h"
#import "YTAuth.h"
#import "YTFeedViews.h"
#import "YTSimpleScreens.h"
#import "YTMetrics.h"
#import "YTSettings.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
@interface YTHomeView () <UITableViewDataSource, UITableViewDelegate>
@end
@implementation YTHomeView {
    UIScrollView *_chipsBar;
    NSMutableArray *_chips;
    UITableView *_table;
    YTStatusView *_status;
    YTRefreshHeader *_refresh;
    YTLoadingRing *_bottomRing;
    NSMutableArray *_rows;
    NSMutableArray *_items;
    BOOL _skeleton;
    BOOL _suggestions;
    YTPager *_pager;
    YTGeneration *_generation;
    NSArray *_categories;
    NSInteger _selectedCategory;
    NSString *_categoryParams;
    NSString *_categoryBrowse;
    NSMutableArray *_groups;
    NSInteger _columns;
    CGFloat _laidOutWidth;
    BOOL _loaded;
    NSString *_identityMark;
    BOOL _hidShorts;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _rows = [NSMutableArray array];
    _groups = [NSMutableArray array];
    _items = [NSMutableArray array];
    _chips = [NSMutableArray array];
    _pager = [[YTPager alloc] init];
    _generation = [[YTGeneration alloc] init];
    _columns = 1;
    _selectedCategory = 0;
    [self setBackgroundColor:[YTTheme background]];
    _chipsBar = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_chipsBar setShowsHorizontalScrollIndicator:NO];
    [_chipsBar setShowsVerticalScrollIndicator:NO];
    [self addSubview:_chipsBar];
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[YTTheme background]];
    [self addSubview:_table];
    [_table setBackgroundView:nil];
    _bottomRing = [[YTLoadingRing alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
    [_bottomRing stop];
    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];
    __weak YTHomeView *weakSelf = self;
    _refresh = [YTRefreshHeader attachedTo:_table action:^{
        [weakSelf reload];
    }];
    _identityMark = [[YTApi identityMark] copy];
    _hidShorts = [YTSettings hidesShorts];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(settingsChanged)
                                                 name:YTSettingsChangedNotification
                                               object:nil];
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)activate {
    if (_loaded) {
        return;
    }
    _loaded = YES;
    [self loadCategories];
    [self reload];
}
- (void)authChanged {
    NSString *now = [YTApi identityMark];
    if ([now isEqualToString:_identityMark]) {
        return;
    }
    _identityMark = [now copy];
    if (_loaded) {
        [self reload];
    }
}
- (void)settingsChanged {
    BOOL hides = [YTSettings hidesShorts];
    if (hides == _hidShorts) {
        return;
    }
    _hidShorts = hides;
    if (_loaded) {
        [self reload];
    }
}
#pragma mark Категории
- (void)loadCategories {
    _categories = [YTApi homeCategories];
    [self rebuildChips];
}
- (void)rebuildChips {
    for (UIView *chip in _chips) {
        [chip removeFromSuperview];
    }
    [_chips removeAllObjects];
    __weak YTHomeView *weakSelf = self;
    for (NSUInteger i = 0; i < [_categories count]; i++) {
        NSDictionary *entry = [_categories objectAtIndex:i];
        YTChipView *chip = [[YTChipView alloc] initWithFrame:CGRectZero];
        [chip setTitle:[entry objectForKey:@"title"]];
        [chip setSelected:((NSInteger)i == _selectedCategory)];
        NSInteger index = (NSInteger)i;
        [chip setOnTap:^{ [weakSelf selectCategory:index]; }];
        [_chipsBar addSubview:chip];
        [_chips addObject:chip];
    }
    [self layoutChips];
}
- (void)selectCategory:(NSInteger)index {
    if (index == _selectedCategory) {
        return;
    }
    _selectedCategory = index;
    NSLog(@"[YouTube/Главная] Таблетка №%ld: %@", (long)index,
          index < (NSInteger)[_categories count]
              ? [[_categories objectAtIndex:index] objectForKey:@"title"] : @"?");
    for (NSUInteger i = 0; i < [_chips count]; i++) {
        [[_chips objectAtIndex:i] setSelected:((NSInteger)i == index)];
    }
    [_items removeAllObjects];
    [_table reloadData];
    [self reload];
}
- (void)layoutChips {
    CGFloat x = 12;
    for (YTChipView *chip in _chips) {
        CGFloat width = [chip widthForTitle];
        [chip setFrame:CGRectMake(x, 6, width, YTChipHeight)];
        x += width + 8;
    }
    [_chipsBar setContentSize:CGSizeMake(x + 4, YTChipsBarHeight)];
}
#pragma mark Загрузка
- (void)reload {
    NSInteger generation = [_generation next];
    [_pager reset];
    if ([_items count] == 0) {
        _skeleton = YES;
        _suggestions = NO;
        [_table setTableHeaderView:nil];
        [_status hide];
        [_table reloadData];
    }
    NSString *query = nil;
    NSString *params = nil;
    NSString *browse = nil;
    if (_selectedCategory > 0 && _selectedCategory < (NSInteger)[_categories count]) {
        NSDictionary *picked = [_categories objectAtIndex:_selectedCategory];
        query = [picked objectForKey:@"query"];
        params = [picked objectForKey:@"params"];
        browse = [picked objectForKey:@"browse"];
    }
    _categoryParams = [params copy];
    _categoryBrowse = [browse copy];
    NSLog(@"[YouTube/Главная] Загрузка: %@",
          [query length] > 0 ? [NSString stringWithFormat:@"поиск «%@»", query]
          : ([params length] > 0 ? [NSString stringWithFormat:@"лента с набором %@", params]
                                 : @"рекомендации"));
    YTAsync(^{
        NSDictionary *feed = [query length] > 0
            ? [YTApi search:query continuation:nil]
            : ([browse length] > 0
                ? [YTApi liveFeed:nil]
                : [YTApi homeFeedWithParams:nil continuation:nil]);
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            [_refresh finish];
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                if (feed == nil && [_items count] > 0) {
                    [self showOffline];
                    return;
                }
                if (![YTAuth isSignedIn] && _selectedCategory == 0) {
                    _skeleton = NO;
                    _suggestions = YES;
                    [self showSuggestionsHeader];
                    [_table reloadData];
                    return;
                }
                if (feed == nil) {
                    _skeleton = NO;
                    _suggestions = NO;
                    [_table setTableHeaderView:nil];
                    [_table reloadData];
                    [self showOffline];
                    return;
                }
                _skeleton = NO;
                _suggestions = NO;
                [_items removeAllObjects];
                [_pager setToken:nil];
                [self rebuildRows];
                [_table setTableHeaderView:nil];
                [_table reloadData];
                [self showEmptyFeed];
                return;
            }
            _skeleton = NO;
            _suggestions = NO;
            [_table setTableHeaderView:nil];
            [_status hide];
            [_items removeAllObjects];
            [_items addObjectsFromArray:items];
            [_groups removeAllObjects];
            [self addShelves:[feed objectForKey:@"groups"]];
            [_pager setToken:[feed objectForKey:@"continuation"]];
            [self rebuildRows];
            [_table reloadData];
            [_table setContentOffset:CGPointZero animated:NO];
            [self fillIfShort];
        });
    });
}
- (void)showEmptyFeed {
    __weak YTHomeView *weakSelf = self;
    [_status showOffline:YTLoc(@"Пока рекомендовать нечего")
                    hint:YTLoc(@"У этого канала ещё нет истории просмотров "
                               @"и подписок — посмотрите что-нибудь, и лента "
                               @"появится")
             actionTitle:YTLoc(@"Обновить")
                  action:^{ [weakSelf reload]; }];
}
- (void)showOffline {
    __weak YTHomeView *weakSelf = self;
    [_status showOffline:YTLoc(@"Нет подключения к интернету")
                    hint:YTLoc(@"Похоже, мы не можем загрузить для вас видео")
             actionTitle:YTLoc(@"Повторить")
                  action:^{ [weakSelf reload]; }];
}
- (void)loadNextPage {
    NSInteger generation = [_generation current];
    NSString *token = [_pager token];
    [_bottomRing start];
    BOOL searching = (_selectedCategory > 0 && [_categoryBrowse length] == 0);
    NSString *browse = [_categoryBrowse copy];
    YTAsync(^{
        NSDictionary *feed = searching
            ? [YTApi search:nil continuation:token]
            : ([browse length] > 0
                ? [YTApi liveFeed:token]
                : [YTApi homeFeedWithParams:nil continuation:token]);
        YTMain(^{
            [_pager finish];
            [_bottomRing stop];
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                [_pager setToken:nil];
                return;
            }
            [_pager setToken:[feed objectForKey:@"continuation"]];
            NSLog(@"[YouTube/Главная] Страница: +%lu, всего %lu, продолжение %@",
                  (unsigned long)[items count], (unsigned long)[_items count],
                  [[feed objectForKey:@"continuation"] length] > 0
                      ? @"есть" : @"НЕТ — лента кончилась");
            if ([_groups count] > 0) {
                NSArray *shelves = [feed objectForKey:@"groups"];
                if ([shelves count] > 0) {
                    [self addShelves:shelves];
                } else {
                    NSMutableDictionary *tail = [_groups lastObject];
                    if ([[tail objectForKey:@"title"] length] > 0) {
                        tail = [NSMutableDictionary dictionaryWithObject:
                            [NSMutableArray array] forKey:@"items"];
                        [_groups addObject:tail];
                    }
                    [[tail objectForKey:@"items"] addObjectsFromArray:items];
                }
                [_items addObjectsFromArray:items];
                [self rebuildRows];
                [_table reloadData];
                [self fillIfShort];
                return;
            }
            NSUInteger before = [_rows count];
            BOOL lastPartial = (before > 0 &&
                [[_rows objectAtIndex:before - 1] count] < (NSUInteger)_columns);
            [_items addObjectsFromArray:items];
            [self rebuildRows];
            NSUInteger firstNewRow = before;
            NSMutableArray *paths = [NSMutableArray array];
            for (NSUInteger i = firstNewRow; i < [_rows count]; i++) {
                [paths addObject:[NSIndexPath indexPathForRow:i inSection:0]];
            }
            [_table beginUpdates];
            if ([paths count] > 0) {
                [_table insertRowsAtIndexPaths:paths
                              withRowAnimation:UITableViewRowAnimationNone];
            }
            if (lastPartial) {
                [_table reloadRowsAtIndexPaths:[NSArray arrayWithObject:
                    [NSIndexPath indexPathForRow:(before - 1) inSection:0]]
                              withRowAnimation:UITableViewRowAnimationNone];
            }
            [_table endUpdates];
            [self fillIfShort];
        });
    });
}
- (void)addShelves:(NSArray *)shelves {
    for (NSDictionary *shelf in shelves) {
        NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary:shelf];
        [copy setObject:[NSMutableArray arrayWithArray:[shelf objectForKey:@"items"]]
                 forKey:@"items"];
        [_groups addObject:copy];
    }
}
- (void)loadMoreInGroup:(NSUInteger)index {
    if (index >= [_groups count]) {
        return;
    }
    NSMutableDictionary *group = [_groups objectAtIndex:index];
    NSString *token = [group objectForKey:@"more"];
    if ([token length] == 0 || [group objectForKey:@"loading"] != nil) {
        return;
    }
    [group setObject:[NSNumber numberWithBool:YES] forKey:@"loading"];
    [self rebuildRows];
    [_table reloadData];
    NSInteger generation = [_generation current];
    YTAsync(^{
        NSMutableArray *fetched = [NSMutableArray array];
        NSString *next = token;
        for (NSUInteger page = 0; page < 4 && [next length] > 0; page++) {
            NSDictionary *feed = [YTApi liveFeed:next];
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                next = nil;
                break;
            }
            [fetched addObjectsFromArray:items];
            next = [feed objectForKey:@"continuation"];
        }
        NSString *tail = next;
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            [group removeObjectForKey:@"loading"];
            if ([tail length] > 0) {
                [group setObject:tail forKey:@"more"];
            } else {
                [group removeObjectForKey:@"more"];
            }
            [[group objectForKey:@"items"] addObjectsFromArray:fetched];
            [_items addObjectsFromArray:fetched];
            NSLog(@"[YouTube/Главная] Полка «%@»: +%lu, всего %lu, ещё %@",
                  [group objectForKey:@"title"], (unsigned long)[fetched count],
                  (unsigned long)[[group objectForKey:@"items"] count],
                  [tail length] > 0 ? @"есть" : @"нет");
            [self rebuildRows];
            [_table reloadData];
        });
    });
}
- (void)rebuildRows {
    [_rows removeAllObjects];
    if ([_groups count] > 0) {
        for (NSUInteger index = 0; index < [_groups count]; index++) {
            NSDictionary *group = [_groups objectAtIndex:index];
            NSString *title = [group objectForKey:@"title"];
            if ([title length] > 0) {
                [_rows addObject:[NSDictionary dictionaryWithObject:title
                                                            forKey:@"shelf"]];
            }
            NSMutableArray *current = nil;
            for (YTVideoItem *item in [group objectForKey:@"items"]) {
                if (current == nil || [current count] >= (NSUInteger)_columns) {
                    current = [NSMutableArray array];
                    [_rows addObject:current];
                }
                [current addObject:item];
            }
            if ([[group objectForKey:@"more"] length] > 0 ||
                [group objectForKey:@"loading"] != nil) {
                [_rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                    [NSNumber numberWithUnsignedInteger:index], @"more",
                    [group objectForKey:@"loading"] != nil
                        ? YTLoc(@"Загрузка…")
                        : YTLoc(@"Показать ещё"), @"label", nil]];
            }
        }
        return;
    }
    NSMutableArray *current = nil;
    for (YTVideoItem *item in _items) {
        if (current == nil || [current count] >= (NSUInteger)_columns) {
            current = [NSMutableArray array];
            [_rows addObject:current];
        }
        [current addObject:item];
    }
}
#pragma mark Таблица
- (NSInteger)skeletonRowCount {
    CGFloat height = [YTSkeletonRowCell heightForWidth:[self bounds].size.width
                                               columns:_columns];
    if (height <= 0) {
        return 0;
    }
    return (NSInteger)ceil([self bounds].size.height / height) + 1;
}
+ (NSArray *)trendingQueries {
    static NSArray *queries = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queries = [[NSArray alloc] initWithObjects:
            YTLoc(@"Музыкальные видео"),
            YTLoc(@"Игровые моменты"),
            YTLoc(@"Кулинарные рецепты"),
            YTLoc(@"Обзоры технологий"),
            YTLoc(@"Трейлеры фильмов"),
            YTLoc(@"Спортивные моменты"),
            YTLoc(@"Комедийные скетчи"),
            YTLoc(@"Сделай сам"),
            nil];
    });
    return queries;
}
- (void)showSuggestionsHeader {
    CGFloat width = [self bounds].size.width;
    CGFloat titleHeight = ceil([YTFontSemiBold(15) lineHeight]);
    UIView *header = [[UIView alloc] initWithFrame:
        CGRectMake(0, 0, width, 8 + titleHeight + 12)];
    [header setBackgroundColor:[YTTheme background]];
    UILabel *title = YTLabel(YTFontSemiBold(15), [UIColor whiteColor], 1);
    [title setText:YTLoc(@"Популярные запросы")];
    [title setFrame:CGRectMake(16, 8, width - 32, titleHeight)];
    [header addSubview:title];
    [_table setTableHeaderView:header];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (_suggestions) {
        return (NSInteger)[[YTHomeView trendingQueries] count];
    }
    return _skeleton ? [self skeletonRowCount] : (NSInteger)[_rows count];
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path {
    if (_suggestions) {
        return 48;
    }
    if (_skeleton) {
        return [YTSkeletonRowCell heightForWidth:[self bounds].size.width
                                         columns:_columns];
    }
    id entry = [_rows objectAtIndex:[path row]];
    if ([entry isKindOfClass:[NSDictionary class]]) {
        return [entry objectForKey:@"more"] != nil ? 52 : 44;
    }
    NSArray *row = (NSArray *)entry;
    if ([row count] == 0) {
        return 0;
    }
    CGFloat available = [self bounds].size.width - YTFeedPadding * 2;
    CGFloat cardWidth = floor((available - YTCardSpacing * (_columns - 1)) / _columns);
    CGFloat height = 0;
    for (YTVideoItem *item in row) {
        height = MAX(height, [YTVideoCard heightForWidth:cardWidth item:item]);
    }
    return height + YTCardSpacing;
}
- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)path {
    if (_suggestions) {
        static NSString *suggestionId = @"suggestion";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:suggestionId];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:suggestionId];
            [cell setSelectionStyle:UITableViewCellSelectionStyleNone];
            UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectZero];
            [icon setTag:101];
            [icon setContentMode:UIViewContentModeScaleAspectFit];
            [[cell contentView] addSubview:icon];
            UILabel *label = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
            [label setTag:102];
            [[cell contentView] addSubview:label];
        }
        [cell setBackgroundColor:[YTTheme background]];
        [[cell contentView] setBackgroundColor:[YTTheme background]];
        CGFloat width = [self bounds].size.width;
        UIImageView *icon = (UIImageView *)[[cell contentView] viewWithTag:101];
        [icon setImage:YTIcon(@"search")];
        [icon setFrame:CGRectMake(28, (48 - 16) / 2, 16, 16)];
        UILabel *label = (UILabel *)[[cell contentView] viewWithTag:102];
        [label setTextColor:[YTTheme primaryText]];
        [label setText:[[YTHomeView trendingQueries] objectAtIndex:[path row]]];
        [label setFrame:CGRectMake(60, 0, width - 60 - 28, 48)];
        return cell;
    }
    if (_skeleton) {
        static NSString *skeletonId = @"skeleton";
        YTSkeletonRowCell *cell = [tableView dequeueReusableCellWithIdentifier:skeletonId];
        if (cell == nil) {
            cell = [[YTSkeletonRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                            reuseIdentifier:skeletonId];
        }
        [cell bindColumns:_columns];
        return cell;
    }
    id entry = [_rows objectAtIndex:[path row]];
    if ([entry isKindOfClass:[NSDictionary class]] &&
        [entry objectForKey:@"more"] != nil) {
        static NSString *moreId = @"more";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:moreId];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:moreId];
            UILabel *label = YTLabel(YTFontMedium(14), [YTTheme primaryText], 1);
            [label setTag:1];
            [label setTextAlignment:NSTextAlignmentCenter];
            [[cell contentView] addSubview:label];
        }
        UILabel *label = (UILabel *)[[cell contentView] viewWithTag:1];
        [cell setBackgroundColor:[YTTheme background]];
        [[cell contentView] setBackgroundColor:[YTTheme background]];
        [label setTextColor:[YTTheme secondaryText]];
        [label setText:[entry objectForKey:@"label"]];
        [label setFrame:CGRectMake(YTFeedPadding, 0,
                                   [self bounds].size.width - YTFeedPadding * 2, 44)];
        return cell;
    }
    if ([entry isKindOfClass:[NSDictionary class]]) {
        static NSString *shelfId = @"shelf";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:shelfId];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:shelfId];
            [cell setSelectionStyle:UITableViewCellSelectionStyleNone];
            UILabel *label = YTLabel(YTFontSemiBold(18), [YTTheme primaryText], 1);
            [label setTag:1];
            [[cell contentView] addSubview:label];
        }
        UILabel *label = (UILabel *)[[cell contentView] viewWithTag:1];
        [cell setBackgroundColor:[YTTheme background]];
        [[cell contentView] setBackgroundColor:[YTTheme background]];
        [label setTextColor:[YTTheme primaryText]];
        [label setText:[entry objectForKey:@"shelf"]];
        [label setFrame:CGRectMake(YTFeedPadding, 12,
                                   [self bounds].size.width - YTFeedPadding * 2, 24)];
        return cell;
    }
    static NSString *identifier = @"row";
    YTFeedRowCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[YTFeedRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                    reuseIdentifier:identifier];
    }
    [cell bindRow:(NSArray *)entry
            width:[self bounds].size.width
          columns:_columns];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (!_suggestions) {
        if (!_skeleton && [path row] < (NSInteger)[_rows count]) {
            id entry = [_rows objectAtIndex:[path row]];
            if ([entry isKindOfClass:[NSDictionary class]] &&
                [entry objectForKey:@"more"] != nil) {
                [tableView deselectRowAtIndexPath:path animated:YES];
                [self loadMoreInGroup:
                    [[entry objectForKey:@"more"] unsignedIntegerValue]];
            }
        }
        return;
    }
    NSString *query = [[YTHomeView trendingQueries] objectAtIndex:[path row]];
    [YTNav push:[[YTSearchViewController alloc] initWithQuery:query]];
}
- (void)fillIfShort {
    if (_skeleton || _suggestions) {
        return;
    }
    if ([_pager claimIfShort:_table]) {
        NSLog(@"[YouTube/Главная] Лента короче экрана — просим продолжение");
        [self loadNextPage];
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [_refresh followScroll];
    if (!_skeleton && [_pager claimOn:scrollView]) {
        [self loadNextPage];
    }
}
- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [_refresh releaseScroll];
}
#pragma mark Раскладка
- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_table setBackgroundColor:[YTTheme background]];
    [_chipsBar setBackgroundColor:[YTTheme background]];
    for (YTChipView *chip in _chips) {
        [chip applyState];
    }
    [_table reloadData];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_chipsBar setFrame:CGRectMake(0, 0, box.size.width, YTChipsBarHeight)];
    CGFloat top = YTChipsBarHeight + 8;
    [_table setFrame:CGRectMake(0, top, box.size.width, box.size.height - top)];
    [_status setFrame:CGRectMake(0, top, box.size.width, box.size.height - top)];
    if (_laidOutWidth == box.size.width) {
        return;
    }
    _laidOutWidth = box.size.width;
    NSInteger columns = YTColumnsForWidth(box.size.width - YTFeedPadding * 2);
    if (columns == _columns) {
        [_table reloadData];
        return;
    }
    _columns = columns;
    [self rebuildRows];
    [_table reloadData];
}
@end
