#import "YTMHomeView.h"

#import <QuartzCore/QuartzCore.h>

#import "YTAuth.h"
#import "YTMAudioEngine.h"
#import "YTMCollectionViewController.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTMusicApi.h"
#import "YTMViews.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTWebAuth.h"

@interface YTMHomeView () <UITableViewDataSource, UITableViewDelegate, YTMInteractionDelegate>
@end

@implementation YTMHomeView {
    CAGradientLayer *_ambientGradient;
    YTMChipsBar *_chipsBar;
    UITableView *_table;
    YTRefreshHeader *_refresh;
    YTStatusView *_status;
    YTLoadingRing *_bottomRing;

    NSArray *_chips;
    NSMutableArray *_shelves;
    NSMutableArray *_serverShelves;
    YTPager *_pager;
    YTGeneration *_gen;
    NSString *_activeParams;
    BOOL _loaded;
    BOOL _loadingMore;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    _shelves = [NSMutableArray array];
    _serverShelves = [NSMutableArray array];
    _pager = [[YTPager alloc] init];
    _gen = [[YTGeneration alloc] init];

    [self setBackgroundColor:[YTTheme background]];

    _ambientGradient = [CAGradientLayer layer];
    [_ambientGradient setColors:@[
        (id)[YTColor(0xFF0E262B) CGColor],
        (id)[YTColor(0xFF030303) CGColor]
    ]];
    [_ambientGradient setLocations:@[@0.0, @1.0]];
    [[self layer] insertSublayer:_ambientGradient atIndex:0];

    _chipsBar = [[YTMChipsBar alloc] initWithFrame:CGRectZero];
    __weak YTMHomeView *weakSelf = self;
    [_chipsBar setOnSelect:^(YTMChip *chip, NSInteger idx) {
        [weakSelf selectChip:chip];
    }];
    [self addSubview:_chipsBar];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[UIColor clearColor]];
    [_table setBackgroundView:nil];
    [self addSubview:_table];

    _bottomRing = [[YTLoadingRing alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
    [_bottomRing stop];

    _refresh = [YTRefreshHeader attachedTo:_table action:^{
        [weakSelf reload];
    }];

    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTWebAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(historyChanged)
                                                 name:YTMAudioHistoryChangedNotification
                                               object:nil];

    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)activate {
    if (!_loaded) {
        _loaded = YES;
        [self reload];
    }
}

- (void)authChanged {
    if (_loaded) {
        [self reload];
    }
}

- (void)historyChanged {
    if (_loaded && [_activeParams length] == 0) {
        [self rebuildRecentShelf];
        [_table reloadData];
    }
}

- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_table setBackgroundColor:[UIColor clearColor]];
    [_chipsBar applyTheme];
    [_table reloadData];
}

- (void)selectChip:(YTMChip *)chip {
    NSString *next = chip.selected ? nil : chip.params;
    _activeParams = [next copy];
    [self reload];
}

- (void)rebuildRecentShelf {
    [_shelves removeAllObjects];
    [_shelves addObjectsFromArray:_serverShelves];

    if ([_activeParams length] > 0) {
        return;
    }

    // Собираем «кубики» Speed Dial (3×3): сперва локальная история,
    // затем дополняем элементами первой полки (до 27 штук = 3 страницы).
    NSMutableArray *pool = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];

    void (^addUnique)(YTMItem *) = ^(YTMItem *it) {
        if (it == nil || [it.thumbnail length] == 0) {
            return;
        }
        NSString *key = it.videoId ?: (it.browseId ?: (it.playlistId ?: it.title));
        if ([key length] == 0 || [seen containsObject:key]) {
            return;
        }
        [seen addObject:key];
        [pool addObject:it];
    };

    for (YTMItem *it in [YTMAudioEngine recentHistory]) {
        addUnique(it);
        if ([pool count] >= 27) { break; }
    }

    // Если среди серверных полок первая — это «Слушать снова» / карусель, добираем из неё
    // (и убираем её дубль, если это та самая верхняя карусель или «Слушать снова»).
    BOOL consumeFirst = NO;
    if ([_shelves count] > 0 && [pool count] < 27) {
        YTMShelf *first = [_shelves objectAtIndex:0];
        if (first.style == YTMShelfCarousel || first.style == YTMShelfQuickPicks) {
            for (YTMItem *it in first.items) {
                addUnique(it);
                if ([pool count] >= 27) { break; }
            }
            NSString *lowTitle = [first.title lowercaseString];
            if ([lowTitle rangeOfString:@"слушать"].location != NSNotFound ||
                [lowTitle rangeOfString:@"listen"].location != NSNotFound ||
                [lowTitle rangeOfString:@"повтор"].location != NSNotFound) {
                consumeFirst = YES;
            }
        }
    }
    if (consumeFirst && [_shelves count] > 0) {
        [_shelves removeObjectAtIndex:0];
    }

    // Добираем из второй полки, если ещё меньше 18 плиток для красивых страниц 3×3
    if ([_shelves count] > 0 && [pool count] < 18) {
        for (YTMShelf *s in _shelves) {
            if (s.style == YTMShelfCarousel) {
                for (YTMItem *it in s.items) {
                    addUnique(it);
                    if ([pool count] >= 27) { break; }
                }
            }
            if ([pool count] >= 18) { break; }
        }
    }

    if ([pool count] > 0) {
        NSUInteger targetCount = [pool count];
        if (targetCount >= 9) {
            targetCount = (targetCount / 9) * 9;
        }
        NSArray *finalItems = [pool subarrayWithRange:NSMakeRange(0, MIN(targetCount, (NSUInteger)27))];

        YTMShelf *dial = [[YTMShelf alloc] init];
        dial.title = @"";
        dial.browseId = @"__local_recent__";
        dial.style = YTMShelfSpeedDial;
        dial.items = finalItems;
        [_shelves insertObject:dial atIndex:0];
    }
}

- (void)reload {
    if ([_shelves count] == 0 && ![_refresh isRefreshing]) {
        [_status showBusy];
    }
    [_pager reset];
    NSInteger g = [_gen next];
    NSString *params = [_activeParams copy];

    YTAsync(^{
        YTMPage *page = [YTMusicApi homeWithParams:params];
        YTMain(^{
            [_refresh finish];
            if (![_gen isCurrent:g]) {
                return;
            }
            if (page == nil || ([page.shelves count] == 0 && [page.chips count] == 0)) {
                if ([_shelves count] == 0) {
                    [_status showOffline:@"Нет подключения"
                                    hint:@"Не удалось загрузить главную YouTube Music"
                             actionTitle:@"Повторить"
                                  action:^{ [self reload]; }];
                }
                return;
            }

            [_status hide];
            _chips = page.chips;
            [_chipsBar setChips:_chips];
            [_chipsBar setHidden:([_chips count] == 0)];

            [_serverShelves removeAllObjects];
            [_serverShelves addObjectsFromArray:(page.shelves ?: @[])];
            [self rebuildRecentShelf];

            [_pager setToken:page.continuation];
            [_table reloadData];
            [self setNeedsLayout];

            // Первая страница Главной на WEB_REMIX отдаёт 2 полки + continuation.
            // Сразу догружаем следующую порцию, чтобы на экране были Quick Picks.
            if ([_pager hasMore]) {
                [self loadMore];
            }
        });
    });
}

- (void)loadMore {
    if (_loadingMore || ![_pager hasMore]) {
        return;
    }
    NSString *tok = [_pager.token copy];
    _loadingMore = YES;
    [_bottomRing start];
    [_table setTableFooterView:_bottomRing];

    NSInteger g = [_gen current];
    YTAsync(^{
        YTMPage *more = [YTMusicApi homeContinuation:tok];
        YTMain(^{
            _loadingMore = NO;
            [_bottomRing stop];
            [_table setTableFooterView:nil];

            if (![_gen isCurrent:g] || more == nil) {
                return;
            }
            [_pager setToken:more.continuation];
            if ([more.shelves count] > 0) {
                [_serverShelves addObjectsFromArray:more.shelves];
                [self rebuildRecentShelf];
                [_table reloadData];
            }
        });
    });
}

#pragma mark Таблица

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[_shelves count];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    YTMShelf *s = [_shelves objectAtIndex:(NSUInteger)indexPath.row];
    return [YTMShelfCell heightForShelf:s width:tableView.bounds.size.width];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"YTMHomeShelf";
    YTMShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[YTMShelfCell alloc] initWithStyle:UITableViewCellStyleDefault
                                   reuseIdentifier:reuse];
    }
    [cell setDelegate:self];
    YTMShelf *s = [_shelves objectAtIndex:(NSUInteger)indexPath.row];
    [cell bindShelf:s width:tableView.bounds.size.width];
    return cell;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [_refresh followScroll];
    if ([_pager claimOn:scrollView]) {
        [self loadMore];
    }
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [_refresh releaseScroll];
}

#pragma mark YTMInteractionDelegate

- (void)ytmDidTapItem:(YTMItem *)item inShelf:(YTMShelf *)shelf atIndex:(NSInteger)index {
    if ([item isPlayable]) {
        if (shelf.style == YTMShelfQuickPicks || shelf.style == YTMShelfList) {
            [[YTMAudioEngine shared] playItems:shelf.items atIndex:index];
        } else {
            [[YTMAudioEngine shared] playItem:item];
        }
        [YTMNowPlayingViewController presentFrom:[YTNav controller]];
    } else if ([item.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:item.browseId
                                                           params:item.params
                                                            title:item.title];
        [YTNav push:vc];
    } else if ([item.playlistId length] > 0) {
        [[YTMAudioEngine shared] playPlaylist:item.playlistId browseId:nil];
        [YTMNowPlayingViewController presentFrom:[YTNav controller]];
    }
}

- (void)ytmDidTapMoreForShelf:(YTMShelf *)shelf {
    if ([shelf.browseId isEqualToString:@"__local_recent__"]) {
        return;
    }
    if ([shelf.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:shelf.browseId
                                                           params:shelf.params
                                                            title:shelf.title];
        [YTNav push:vc];
    }
}

#pragma mark Раскладка

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_ambientGradient setFrame:CGRectMake(0, 0, box.size.width, MIN((CGFloat)300, box.size.height))];
    CGFloat y = 0;

    if (![_chipsBar isHidden]) {
        [_chipsBar setFrame:CGRectMake(0, 0, box.size.width, 46)];
        y = 46;
    }

    CGRect body = CGRectMake(0, y, box.size.width, MAX(0, box.size.height - y));
    [_table setFrame:body];
    [_status setFrame:body];
}

@end
