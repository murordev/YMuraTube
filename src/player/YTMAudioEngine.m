#import "YTMAudioEngine.h"

#import "YTApi.h"
#import "YTDislikes.h"
#import "YTHlsProxy.h"
#import "YTJson.h"
#import "YTMModels.h"
#import "YTMusicApi.h"
#import "YTNowPlaying.h"
#import "YTStreams.h"
#import "YTUtil.h"

NSString *const YTMAudioStateChangedNotification = @"YTMAudioStateChanged";
NSString *const YTMAudioProgressNotification = @"YTMAudioProgress";
NSString *const YTMAudioQueueChangedNotification = @"YTMAudioQueueChanged";
NSString *const YTMAudioExtrasChangedNotification = @"YTMAudioExtrasChanged";
NSString *const YTMAudioHistoryChangedNotification = @"YTMAudioHistoryChanged";

static NSString *const YTMRecentHistoryKey = @"YTMRecentHistoryV1";

@implementation YTMAudioEngine {
    NSMutableArray *_queue;
    NSMutableArray *_originalQueue;
    NSInteger _currentIndex;

    AVPlayer *_player;
    id _timeObserver;
    NSInteger _loadToken;

    NSDictionary *_playerResponse;
    NSString *_lyricsBrowseId;
    NSString *_relatedBrowseId;

    BOOL _userRatedThisTrack;
    NSTimeInterval _lastReportedPos;
    BOOL _sentInitialReport;
}

+ (YTMAudioEngine *)shared {
    static YTMAudioEngine *one = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        one = [[YTMAudioEngine alloc] init];
    });
    return one;
}

- (id)init {
    self = [super init];
    if (self != nil) {
        _queue = [NSMutableArray array];
        _originalQueue = [NSMutableArray array];
        _currentIndex = -1;
        _repeatMode = YTMRepeatOff;

        // Строковое имя, чтобы не тянуть слабый символ iOS 6+ на iOS 5.1.
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleAudioInterruption:)
                                                     name:@"AVAudioSessionInterruptionNotification"
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (YTMItem *)currentItem {
    if (_currentIndex >= 0 && _currentIndex < (NSInteger)[_queue count]) {
        return [_queue objectAtIndex:(NSUInteger)_currentIndex];
    }
    return nil;
}

- (NSArray *)queue {
    return [_queue copy];
}

- (BOOL)hasActiveTrack {
    return [self currentItem] != nil;
}

- (void)postState {
    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioStateChangedNotification
                                                        object:self];
}

- (void)postProgress {
    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioProgressNotification
                                                        object:self];
}

#pragma mark Локальная история

+ (NSArray *)recentHistory {
    NSArray *raw = [[NSUserDefaults standardUserDefaults] arrayForKey:YTMRecentHistoryKey];
    if (![raw isKindOfClass:[NSArray class]]) {
        return @[];
    }
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *d in raw) {
        if (![d isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        YTMItem *it = [[YTMItem alloc] init];
        it.kind = YTMItemSong;
        it.videoId = [d objectForKey:@"videoId"];
        it.playlistId = [d objectForKey:@"playlistId"];
        it.title = [d objectForKey:@"title"];
        it.subtitle = [d objectForKey:@"subtitle"];
        it.artistName = [d objectForKey:@"artistName"];
        it.duration = [d objectForKey:@"duration"];
        it.thumbnail = [d objectForKey:@"thumbnail"];
        if ([it.videoId length] > 0 && [it.title length] > 0) {
            [items addObject:it];
        }
    }
    return items;
}

- (void)recordHistory:(YTMItem *)item {
    if ([item.videoId length] == 0 || [item.title length] == 0) {
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSArray *existing = [defaults arrayForKey:YTMRecentHistoryKey];
    NSMutableArray *updated = [NSMutableArray array];

    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    [entry setObject:item.videoId forKey:@"videoId"];
    [entry setObject:item.title forKey:@"title"];
    if ([item.playlistId length] > 0) { [entry setObject:item.playlistId forKey:@"playlistId"]; }
    if ([item.subtitle length] > 0) { [entry setObject:item.subtitle forKey:@"subtitle"]; }
    if ([item.artistName length] > 0) { [entry setObject:item.artistName forKey:@"artistName"]; }
    if ([item.duration length] > 0) { [entry setObject:item.duration forKey:@"duration"]; }
    if ([item.thumbnail length] > 0) { [entry setObject:item.thumbnail forKey:@"thumbnail"]; }

    [updated addObject:entry];

    if ([existing isKindOfClass:[NSArray class]]) {
        for (NSDictionary *d in existing) {
            if (![d isKindOfClass:[NSDictionary class]]) {
                continue;
            }
            if ([[d objectForKey:@"videoId"] isEqualToString:item.videoId]) {
                continue;
            }
            [updated addObject:d];
            if ([updated count] >= 50) {
                break;
            }
        }
    }

    [defaults setObject:updated forKey:YTMRecentHistoryKey];
    [defaults synchronize];

    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioHistoryChangedNotification
                                                        object:nil];
}

#pragma mark Запуск и очередь

- (void)playItem:(YTMItem *)item {
    if (item == nil) {
        return;
    }

    if ([item.videoId length] == 0 && ([item.playlistId length] > 0 || [item.browseId length] > 0)) {
        [self playPlaylist:item.playlistId browseId:item.browseId];
        return;
    }

    if ([item.videoId length] == 0) {
        return;
    }

    _shuffleEnabled = NO;
    [_queue removeAllObjects];
    [_queue addObject:item];
    _originalQueue = [_queue mutableCopy];
    _currentIndex = 0;

    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioQueueChangedNotification
                                                        object:self];

    [self startCurrentTrackFetchQueue:YES];
}

- (void)playItems:(NSArray *)items atIndex:(NSInteger)index {
    NSMutableArray *playable = [NSMutableArray array];
    NSInteger mappedIndex = 0;

    for (NSUInteger i = 0; i < [items count]; i++) {
        YTMItem *it = [items objectAtIndex:i];
        if ([it.videoId length] > 0) {
            if ((NSInteger)i == index) {
                mappedIndex = (NSInteger)[playable count];
            }
            [playable addObject:it];
        }
    }

    if ([playable count] == 0) {
        return;
    }

    _shuffleEnabled = NO;
    _queue = playable;
    _originalQueue = [playable mutableCopy];
    _currentIndex = mappedIndex;

    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioQueueChangedNotification
                                                        object:self];

    [self startCurrentTrackFetchQueue:([_queue count] <= 1)];
}

- (void)playPlaylist:(NSString *)playlistId browseId:(NSString *)browseId {
    _loadToken++;
    NSInteger token = _loadToken;

    _isLoading = YES;
    _errorMessage = nil;
    [self postState];

    YTAsync(^{
        NSString *targetPlaylist = playlistId;
        NSArray *items = nil;

        if ([browseId length] > 0 && [targetPlaylist length] == 0) {
            YTMPage *page = [YTMusicApi browse:browseId params:nil];
            targetPlaylist = page.playAllPlaylistId;
            for (YTMShelf *s in page.shelves) {
                NSMutableArray *tracks = [NSMutableArray array];
                for (YTMItem *it in s.items) {
                    if ([it.videoId length] > 0) {
                        [tracks addObject:it];
                    }
                }
                if ([tracks count] > 0) {
                    items = tracks;
                    break;
                }
            }
        }

        if ([items count] == 0 && [targetPlaylist length] > 0) {
            NSDictionary *q = [YTMusicApi queueForVideo:nil playlist:targetPlaylist];
            items = [q objectForKey:@"items"];
        }

        YTMain(^{
            if (token != _loadToken) {
                return;
            }
            if ([items count] > 0) {
                [self playItems:items atIndex:0];
            } else {
                _isLoading = NO;
                _errorMessage = @"Не удалось загрузить треки";
                [self postState];
            }
        });
    });
}

- (void)releasePlayerOnly {
    if (_timeObserver != nil && _player != nil) {
        [_player removeTimeObserver:_timeObserver];
        _timeObserver = nil;
    }

    if (_player != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:AVPlayerItemDidPlayToEndTimeNotification
                                                      object:[_player currentItem]];
        @try {
            [[_player currentItem] removeObserver:self forKeyPath:@"status"];
        } @catch (id e) {}
        [_player pause];
        [_player replaceCurrentItemWithPlayerItem:nil];
        _player = nil;
    }
}

- (void)setVideoMode:(BOOL)videoMode {
    if (_videoMode == videoMode) {
        return;
    }
    _videoMode = videoMode;

    if ([self hasActiveTrack]) {
        NSTimeInterval resume = _currentTime;
        [self startCurrentTrackFetchQueue:NO resumeAt:resume];
    } else {
        [self postState];
    }
}

- (void)startCurrentTrackFetchQueue:(BOOL)fetchQueue {
    [self startCurrentTrackFetchQueue:fetchQueue resumeAt:0];
}

- (void)startCurrentTrackFetchQueue:(BOOL)fetchQueue resumeAt:(NSTimeInterval)resumeAt {
    YTMItem *item = [self currentItem];
    if (item == nil || [item.videoId length] == 0) {
        return;
    }

    _loadToken++;
    NSInteger token = _loadToken;

    [self releasePlayerOnly];
    [[YTHlsProxy shared] close];

    _isPlaying = NO;
    _isLoading = YES;
    _errorMessage = nil;
    _currentTime = resumeAt;
    _duration = 0;
    _lyricsText = nil;
    _lyricsFooter = nil;
    _lyricsBrowseId = nil;
    _relatedBrowseId = nil;
    _relatedPage = nil;
    _rating = nil;
    _likeCountText = nil;
    _dislikeCountText = nil;
    _queueTitle = nil;
    _userRatedThisTrack = NO;
    _playerResponse = nil;
    _sentInitialReport = NO;
    _lastReportedPos = 0;

    [self recordHistory:item];
    [self postState];
    [self postProgress];

    NSString *videoId = [item.videoId copy];
    NSString *playlistId = [item.playlistId copy];
    NSInteger height = _videoMode ? 720 : 144;

    // 1. Загружаем поток воспроизведения
    YTAsync(^{
        NSDictionary *resp = nil;
        BOOL botGate = NO;
        NSString *streamUrl = [YTMusicApi resolveStreamForVideo:videoId
                                                      maxHeight:height
                                                 playerResponse:&resp
                                                        botGate:&botGate];
        NSTimeInterval len = [YTStreams lengthIn:resp];

        YTMain(^{
            if (token != _loadToken) {
                return;
            }

            if ([streamUrl length] == 0) {
                _isLoading = NO;
                _errorMessage = botGate
                    ? @"Требуется вход в браузере (проверка YouTube)"
                    : @"Поток недоступен";
                [self postState];
                return;
            }

            _playerResponse = resp;
            if (len > 0) {
                _duration = len;
            }
            [self beginPlaybackWithUrl:streamUrl item:item resumeAt:resumeAt token:token];
        });
    });

    // 2. Параллельно грузим очередь («Далее»), ID текста и ID похожих
    YTAsync(^{
        NSDictionary *q = [YTMusicApi queueForVideo:videoId playlist:playlistId];
        if (q == nil) {
            return;
        }

        YTMain(^{
            if (token != _loadToken) {
                return;
            }

            _lyricsBrowseId = [q objectForKey:@"lyricsBrowseId"];
            _relatedBrowseId = [q objectForKey:@"relatedBrowseId"];
            NSString *qt = [q objectForKey:@"title"];
            if ([qt length] > 0) {
                _queueTitle = [qt copy];
            }

            NSString *serverRating = [q objectForKey:@"rating"];
            if (!_userRatedThisTrack && [serverRating length] > 0) {
                _rating = [serverRating isEqualToString:@"none"] ? nil : [serverRating copy];
            }
            [self postState];

            if (fetchQueue) {
                NSArray *qItems = [q objectForKey:@"items"];
                if ([qItems count] > 1) {
                    NSInteger idx = [[q objectForKey:@"currentIndex"] integerValue];
                    if (idx < 0 || idx >= (NSInteger)[qItems count]) {
                        idx = 0;
                    }
                    // Оставляем текущий элемент как активный, а хвост берём из очереди
                    NSMutableArray *merged = [NSMutableArray arrayWithArray:qItems];
                    YTMItem *cur = [self currentItem];
                    BOOL found = NO;
                    for (NSUInteger i = 0; i < [merged count]; i++) {
                        if ([[[merged objectAtIndex:i] videoId] isEqualToString:cur.videoId]) {
                            _currentIndex = (NSInteger)i;
                            found = YES;
                            break;
                        }
                    }
                    if (!found && cur != nil) {
                        [merged insertObject:cur atIndex:0];
                        _currentIndex = 0;
                    }
                    _queue = merged;
                    _originalQueue = [merged mutableCopy];

                    [[NSNotificationCenter defaultCenter]
                        postNotificationName:YTMAudioQueueChangedNotification
                                      object:self];
                }
            }

            [[NSNotificationCenter defaultCenter]
                postNotificationName:YTMAudioExtrasChangedNotification
                              object:self];
        });
    });

    // 3. Параллельно грузим счётчик лайков и дизлайков
    YTAsync(^{
        NSDictionary *details = [YTApi videoDetails:videoId];
        NSString *likes = [details objectForKey:@"likes"];
        NSNumber *dislikes = [YTDislikes countFor:videoId];
        NSString *disStr = nil;
        if (dislikes != nil) {
            long long d = [dislikes longLongValue];
            if (d >= 1000000) {
                disStr = [NSString stringWithFormat:@"%.1fM", d / 1000000.0];
            } else if (d >= 1000) {
                disStr = [NSString stringWithFormat:@"%.0fK", d / 1000.0];
            } else if (d > 0) {
                disStr = [NSString stringWithFormat:@"%lld", d];
            }
        }
        YTMain(^{
            if (token != _loadToken) {
                return;
            }
            if ([likes length] > 0) {
                _likeCountText = [likes copy];
            }
            if ([disStr length] > 0) {
                _dislikeCountText = [disStr copy];
            }
            [self postState];
        });
    });
}

- (void)beginPlaybackWithUrl:(NSString *)urlString
                        item:(YTMItem *)item
                    resumeAt:(NSTimeInterval)resumeAt
                       token:(NSInteger)token {
    NSURL *url = [NSURL URLWithString:urlString];
    if (url == nil) {
        _isLoading = NO;
        _errorMessage = @"Неверный адрес потока";
        [self postState];
        return;
    }

    AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:url];
    [playerItem addObserver:self
                 forKeyPath:@"status"
                    options:NSKeyValueObservingOptionNew
                    context:NULL];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(trackDidFinish:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:playerItem];

    _player = [AVPlayer playerWithPlayerItem:playerItem];
    if ([_player respondsToSelector:@selector(setAllowsExternalPlayback:)]) {
        [_player setAllowsExternalPlayback:NO];
    }
    
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *error = nil;

    if ([session respondsToSelector:@selector(setActive:withOptions:error:)]) {
        [session setActive:YES withOptions:0 error:&error];
    } else {
        [session setActive:YES error:&error];
    }

    if (resumeAt > 1.0) {
        [_player seekToTime:CMTimeMakeWithSeconds(resumeAt, 600)];
    }
    [_player play];
    _isPlaying = YES;
    _isLoading = NO;

    NSString *artist = [item.artistName length] > 0 ? item.artistName : [item displaySubtitle];
    [YTNowPlaying showTitle:item.title
                    channel:artist
                    artwork:item.thumbnail
                     player:_player
                   duration:_duration];

    __weak YTMAudioEngine *weakSelf = self;
    [YTNowPlaying takeCommandsPlay:^{ [weakSelf play]; }
                             pause:^{ [weakSelf pause]; }
                              next:^{ [weakSelf playNext]; }
                              prev:^{ [weakSelf playPrevious]; }
                            seekTo:^(NSTimeInterval sec) { [weakSelf seekTo:sec]; }];

    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, 600)
                                                          queue:dispatch_get_main_queue()
                                                     usingBlock:^(CMTime time) {
        [weakSelf onTick:time token:token];
    }];

    [self postState];
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    if (![keyPath isEqualToString:@"status"]) {
        return;
    }

    AVPlayerItem *item = (AVPlayerItem *)object;
    if (item != [_player currentItem]) {
        return;
    }

    if ([item status] == AVPlayerItemStatusReadyToPlay) {
        NSTimeInterval itemDur = CMTimeGetSeconds([item duration]);
        if (!isnan(itemDur) && !isinf(itemDur) && itemDur > 0 && _duration <= 0) {
            _duration = itemDur;
        }
        [YTNowPlaying refreshWithPlayer:_player duration:_duration];
        [self postState];
    } else if ([item status] == AVPlayerItemStatusFailed) {
        NSLog(@"[YMuraTube/Плеер] Ошибка воспроизведения: %@", [[item error] localizedDescription]);
        _isPlaying = NO;
        _isLoading = NO;
        _errorMessage = @"Не удалось воспроизвести трек";
        [self postState];
    }
}

- (void)onTick:(CMTime)time token:(NSInteger)token {
    if (token != _loadToken || _player == nil) {
        return;
    }

    NSTimeInterval sec = CMTimeGetSeconds(time);
    if (!isnan(sec) && !isinf(sec) && sec >= 0) {
        _currentTime = sec;
    }

    if (_duration <= 0 && [_player currentItem] != nil) {
        NSTimeInterval d = CMTimeGetSeconds([[_player currentItem] duration]);
        if (!isnan(d) && !isinf(d) && d > 0) {
            _duration = d;
        }
    }

    // Отчёт в историю YouTube каждые 30 секунд
    if (_playerResponse != nil && _isPlaying) {
        if (!_sentInitialReport && _currentTime > 2.0) {
            _sentInitialReport = YES;
            _lastReportedPos = _currentTime;
            NSDictionary *pr = _playerResponse;
            NSTimeInterval pos = _currentTime;
            YTAsync(^{ [YTApi reportWatched:pr position:pos from:-1 elapsed:pos final:NO]; });
        } else if (_sentInitialReport && _currentTime - _lastReportedPos >= 30.0) {
            NSTimeInterval from = _lastReportedPos;
            NSTimeInterval pos = _currentTime;
            _lastReportedPos = pos;
            NSDictionary *pr = _playerResponse;
            YTAsync(^{ [YTApi reportWatched:pr position:pos from:from elapsed:(pos - from) final:NO]; });
        }
    }

    [self postProgress];
}

- (void)trackDidFinish:(NSNotification *)note {
    if (_repeatMode == YTMRepeatOne) {
        _currentTime = 0;
        [self postProgress];
        if (_player != nil) {
            NSInteger token = _loadToken;
            __weak YTMAudioEngine *weakSelf = self;
            [_player seekToTime:kCMTimeZero
                toleranceBefore:kCMTimeZero
                 toleranceAfter:kCMTimeZero
              completionHandler:^(BOOL finished) {
                if (token != _loadToken) {
                    return;
                }
                if (finished) {
                    [weakSelf play];
                } else {
                    [weakSelf startCurrentTrackFetchQueue:NO];
                }
            }];
        } else {
            [self startCurrentTrackFetchQueue:NO];
        }
        return;
    }

    if (_currentIndex + 1 < (NSInteger)[_queue count]) {
        _currentIndex++;
        [self startCurrentTrackFetchQueue:NO];
    } else if (_repeatMode == YTMRepeatAll && [_queue count] > 0) {
        _currentIndex = 0;
        [self startCurrentTrackFetchQueue:NO];
    } else {
        _isPlaying = NO;
        [self postState];
    }
}

#pragma mark Управление

- (void)togglePlayPause {
    if (_isPlaying) {
        [self pause];
    } else {
        [self play];
    }
}

- (void)play {
    if (_player == nil) {
        return;
    }
    [_player play];
    _isPlaying = YES;
    [YTNowPlaying refreshWithPlayer:_player duration:_duration];
    [self postState];
}

- (void)pause {
    if (_player == nil) {
        return;
    }
    [_player pause];
    _isPlaying = NO;
    [YTNowPlaying refreshWithPlayer:_player duration:_duration];
    [self postState];
}

- (void)playNext {
    if ([_queue count] == 0) {
        return;
    }
    if (_currentIndex + 1 < (NSInteger)[_queue count]) {
        _currentIndex++;
        [self startCurrentTrackFetchQueue:NO];
    } else if (_repeatMode == YTMRepeatAll) {
        _currentIndex = 0;
        [self startCurrentTrackFetchQueue:NO];
    }
}

- (void)playPrevious {
    if (_currentTime > 4.0) {
        [self seekTo:0];
        return;
    }
    if ([_queue count] == 0) {
        return;
    }
    if (_currentIndex > 0) {
        _currentIndex--;
        [self startCurrentTrackFetchQueue:NO];
    } else {
        [self seekTo:0];
    }
}

- (void)playAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[_queue count]) {
        return;
    }
    _currentIndex = index;
    [self startCurrentTrackFetchQueue:NO];
}

- (void)seekTo:(NSTimeInterval)seconds {
    if (_player == nil) {
        return;
    }
    NSTimeInterval clamped = MAX(0, seconds);
    if (_duration > 0 && clamped > _duration) {
        clamped = _duration;
    }
    _currentTime = clamped;
    [_player seekToTime:CMTimeMakeWithSeconds(clamped, 600)];
    [YTNowPlaying refreshWithPlayer:_player duration:_duration];
    [self postProgress];
}

- (void)toggleShuffle {
    _shuffleEnabled = !_shuffleEnabled;
    YTMItem *cur = [self currentItem];

    if (_shuffleEnabled) {
        NSMutableArray *rest = [NSMutableArray arrayWithArray:_originalQueue];
        if (cur != nil) {
            [rest removeObject:cur];
        }
        for (NSUInteger i = [rest count]; i > 1; i--) {
            NSUInteger j = arc4random_uniform((uint32_t)i);
            [rest exchangeObjectAtIndex:i - 1 withObjectAtIndex:j];
        }
        if (cur != nil) {
            [rest insertObject:cur atIndex:0];
            _currentIndex = 0;
        }
        _queue = rest;
    } else {
        _queue = [_originalQueue mutableCopy];
        if (cur != nil) {
            NSUInteger idx = [_queue indexOfObject:cur];
            _currentIndex = (idx != NSNotFound) ? (NSInteger)idx : 0;
        }
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioQueueChangedNotification
                                                        object:self];
    [self postState];
}

- (void)cycleRepeatMode {
    if (_repeatMode == YTMRepeatOff) {
        _repeatMode = YTMRepeatAll;
    } else if (_repeatMode == YTMRepeatAll) {
        _repeatMode = YTMRepeatOne;
    } else {
        _repeatMode = YTMRepeatOff;
    }
    [self postState];
}

- (void)rateCurrent:(NSString *)action {
    YTMItem *cur = [self currentItem];
    if ([cur.videoId length] == 0) {
        return;
    }
    NSString *prev = [_rating copy];
    NSString *next = ([_rating isEqualToString:action]) ? @"none" : action;
    _userRatedThisTrack = YES;
    _rating = [next isEqualToString:@"none"] ? nil : next;
    [self postState];

    NSString *vid = [cur.videoId copy];
    NSInteger token = _loadToken;
    YTAsync(^{
        BOOL ok = [YTMusicApi rateTrack:vid as:next];
        if (!ok) {
            YTMain(^{
                if (token == _loadToken) {
                    _rating = prev;
                    [self postState];
                }
            });
        }
    });
}

- (void)stop {
    _loadToken++;
    [self releasePlayerOnly];
    [[YTHlsProxy shared] close];
    [YTNowPlaying releaseCommands];
    [YTNowPlaying clear];
    [_queue removeAllObjects];
    [_originalQueue removeAllObjects];
    _currentIndex = -1;
    _isPlaying = NO;
    _isLoading = NO;
    [self postState];
}

#pragma mark Текст и Похожие

- (void)loadLyricsIfNeeded {
    if ([_lyricsText length] > 0 || _lyricsLoading || [_lyricsBrowseId length] == 0) {
        return;
    }
    _lyricsLoading = YES;
    NSInteger token = _loadToken;
    NSString *bid = [_lyricsBrowseId copy];
    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioExtrasChangedNotification
                                                        object:self];

    YTAsync(^{
        NSDictionary *res = [YTMusicApi lyricsForBrowseId:bid];
        YTMain(^{
            if (token != _loadToken) {
                return;
            }
            _lyricsLoading = NO;
            _lyricsText = [res objectForKey:@"text"];
            _lyricsFooter = [res objectForKey:@"footer"];
            [[NSNotificationCenter defaultCenter]
                postNotificationName:YTMAudioExtrasChangedNotification
                              object:self];
        });
    });
}

- (void)loadRelatedIfNeeded {
    if (_relatedPage != nil || _relatedLoading || [_relatedBrowseId length] == 0) {
        return;
    }
    _relatedLoading = YES;
    NSInteger token = _loadToken;
    NSString *bid = [_relatedBrowseId copy];
    [[NSNotificationCenter defaultCenter] postNotificationName:YTMAudioExtrasChangedNotification
                                                        object:self];

    YTAsync(^{
        YTMPage *page = [YTMusicApi relatedForBrowseId:bid];
        YTMain(^{
            if (token != _loadToken) {
                return;
            }
            _relatedLoading = NO;
            _relatedPage = page;
            [[NSNotificationCenter defaultCenter]
                postNotificationName:YTMAudioExtrasChangedNotification
                              object:self];
        });
    });
}

#pragma mark Прерывания звука

- (void)handleAudioInterruption:(NSNotification *)note {
    NSDictionary *info = [note userInfo];
    NSInteger type = [[info objectForKey:@"AVAudioSessionInterruptionTypeKey"] integerValue];
    if (type == 1) {
        if (_isPlaying) {
            [self pause];
        }
    } else if (type == 0) {
        NSInteger opts = [[info objectForKey:@"AVAudioSessionInterruptionOptionKey"] integerValue];
        // На iOS 6+ (или если пришёл флаг shouldResume) поднимаем сессию и возобновляем воспроизведение
        NSError *activeError = nil;
        AVAudioSession *session = [AVAudioSession sharedInstance];
        if ([session respondsToSelector:@selector(setActive:withOptions:error:)]) {
            [session setActive:YES withOptions:0 error:&activeError];
        } else {
            [session setActive:YES error:&activeError];
        }
        if (activeError != nil) {
            NSLog(@"[YMuraTube/Аудио] Ошибка активации сессии после прерывания: %@", [activeError localizedDescription]);
        }
        if ((opts & 1) || _isPlaying) {
            [self play];
        }
    }
}

@end
