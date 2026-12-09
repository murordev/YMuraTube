#import "YTMExploreView.h"

#import "YTMAudioEngine.h"
#import "YTMCollectionViewController.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTMusicApi.h"
#import "YTMViews.h"
#import "YTTheme.h"
#import "YTUtil.h"

@interface YTMExploreView () <UITableViewDataSource, UITableViewDelegate, YTMInteractionDelegate>
@end

@implementation YTMExploreView {
    UITableView *_table;
    YTRefreshHeader *_refresh;
    YTStatusView *_status;
    NSArray *_shelves;
    YTGeneration *_gen;
    BOOL _loaded;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    _gen = [[YTGeneration alloc] init];
    [self setBackgroundColor:[YTTheme background]];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[YTTheme background]];
    [_table setBackgroundView:nil];
    [self addSubview:_table];

    __weak YTMExploreView *weakSelf = self;
    _refresh = [YTRefreshHeader attachedTo:_table action:^{
        [weakSelf reload];
    }];

    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];

    return self;
}

- (void)activate {
    if (!_loaded) {
        _loaded = YES;
        [self reload];
    }
}

- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_table setBackgroundColor:[YTTheme background]];
    [_table reloadData];
}

- (void)reload {
    if ([_shelves count] == 0 && ![_refresh isRefreshing]) {
        [_status showBusy];
    }
    NSInteger g = [_gen next];

    YTAsync(^{
        YTMPage *page = [YTMusicApi explore];
        YTMain(^{
            [_refresh finish];
            if (![_gen isCurrent:g]) {
                return;
            }
            if (page == nil || [page.shelves count] == 0) {
                if ([_shelves count] == 0) {
                    [_status showOffline:@"Нет подключения"
                                    hint:@"Не удалось загрузить Навигатор"
                             actionTitle:@"Повторить"
                                  action:^{ [self reload]; }];
                }
                return;
            }
            [_status hide];
            _shelves = page.shelves;
            [_table reloadData];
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
    static NSString *reuse = @"YTMExploreShelf";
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
    if ([shelf.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:shelf.browseId
                                                           params:shelf.params
                                                            title:shelf.title];
        [YTNav push:vc];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_table setFrame:box];
    [_status setFrame:box];
}

@end
