#import <UIKit/UIKit.h>
@class DeckControls, DeckMusic, DeckLyrics, DeckOBS, DeckApps, DeckStats, DeckClock;

@interface Dashboard : UIViewController <UIAlertViewDelegate> {
    DeckControls *_controls;
    DeckMusic *_music;
    DeckLyrics *_lyricsView;
    DeckOBS *_obsView;
    DeckApps *_appsView;
    DeckStats *_statsView;
    DeckClock *_deskClock;
    UIButton *_statsButton;
    UILabel *_cpuMini,*_ramMini,*_statsCaption;
    UIProgressView *_cpuBar,*_ramBar;
    UIImageView *_brandMark;
    BOOL _didShowBrand;
    UILabel *_titleLabel, *_timeLabel, *_dateLabel, *_connection;
    UIButton *_homeButton, *_clockExit;
    NSArray *_tiles;
    NSTimer *_clockTimer;
    NSDateFormatter *_timeFormatter, *_dateFormatter;
    NSInteger _page;
    BOOL _healthBusy;
    BOOL _pairBusy;
    NSTimeInterval _healthDue;
}
@end
