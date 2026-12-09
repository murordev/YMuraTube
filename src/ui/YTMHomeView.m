#import "YTMHomeView.h"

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
    YTMChipsBar *_chipsBar;
    UITableView *_table;
    YTRefreshHeader *_refresh;
    YTStatusView *_status;
    YTLoadingRing *_bottomRing;

    NSArray *_chips;
    NSMutableArray *_shelves;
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
    _pager = [[YTPager alloc] init];
    _gen = [[YTGeneration alloc] init];

    [self setBackgroundColor:[YTTheme background]];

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
    [_table setBackgroundColor:[YTTheme background]];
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
    [_table setBackgroundColor:[YTTheme background]];
    [_chipsBar applyTheme];
    [_table reloadData];
}

- (void)selectChip:(YTMChip *)chip {
    NSString *next = chip.selected ? nil : chip.params;
    _activeParams = [next copy];
    [self reload];
}

- (void)rebuildRecentShelf {
    // Удаляем прежнюю локальную полку «Слушать снова», если она уже в списке
    if ([_shelves count] > 0) {
        YTMShelf *first = [_shelves objectAtIndex:0];
        if ([first.browseId isEqualToString:@"__local_recent__"]) {
            [_shelves removeObjectAtIndex:0];
        }
    }

    if ([_activeParams length] > 0) {
        return;
    }

    NSArray *recent = [YTMAudioEngine recentHistory];
    if ([recent count] > 0) {
        YTMShelf *s = [[YTMShelf alloc] init];
        s.title = @"Слушать снова";
        s.browseId = @"__local_recent__";
        s.style = YTMShelfCarousel;
        s.items = recent;
        [_shelves insertObject:s atIndex:0];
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

            [_shelves removeAllObjects];
            [_shelves addObjectsFromArray:(page.shelves ?: @[])];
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
                [_shelves addObjectsFromArray:more.shelves];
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
