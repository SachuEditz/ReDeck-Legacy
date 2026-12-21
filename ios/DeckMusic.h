#import <UIKit/UIKit.h>
@class DeckSpotify;
@interface DeckMusic : UIView <UIAlertViewDelegate, UITableViewDataSource, UITableViewDelegate> {
    DeckSpotify *_spotifyView;
    UIScrollView *_advanced;
    UIButton *_advancedButton, *_advancedBack, *_gamingButton, *_shuffleButton, *_repeatButton, *_refreshButton, *_queueButton;
    UILabel *_advancedStatus;
    UISlider *_seek;
    UITableView *_queueTable;
    UIButton *_queueOpen, *_queuePlay, *_queueRemove;
    UILabel *_queueSelection;
    NSDictionary *_queueData;
    NSString *_queuePending;
    NSInteger _queueIndex;
    BOOL _queueRefreshAfterState;
    BOOL _advancedMode, _advancedGaming, _advancedKnown;
    UIImageView *_art;
    UILabel *_song, *_artist, *_status, *_elapsed, *_total;
    UIProgressView *_progress;
    UIButton *_toggle, *_next, *_previous, *_source;
    NSString *_session, *_track, *_artTrack, *_selected;
    NSArray *_sessions;
    BOOL _busy, _playing, _artWanted;
    NSTimeInterval _due, _anchor;
    double _position, _duration;
}
- (void)tick;
@end
