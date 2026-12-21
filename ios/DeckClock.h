#import <UIKit/UIKit.h>
@class PCClockArt;
@interface DeckClock : UIView <UITableViewDataSource,UITableViewDelegate,UIGestureRecognizerDelegate> {
    PCClockArt *_art;
    UILabel *_time,*_ampm,*_date,*_name,*_status,*_song,*_flipHour,*_flipMinute,*_flipSecond,*_fontPreview;
    UIButton *_home,*_themes,*_prev,*_next,*_secondsButton,*_motionButton,*_musicButton,*_accentButton,*_fontButton,*_done;
    UIView *_gallery,*_flipPanel,*_flipLeft,*_flipRight,*_flipLineLeft,*_flipLineRight,*_flipThird,*_flipLineThird,*_spark;
    UITableView *_table;
    NSArray *_fontOptions;
    NSArray *_meters,*_meterTracks,*_meterFills,*_meterNames;
    NSDateFormatter *_shortTime,*_longTime,*_period,*_dateFormat;
    NSInteger _theme,_accent,_generation;
    BOOL _seconds,_motion,_music,_chrome,_metricsBusy,_musicBusy;
    NSTimeInterval _metricsDue,_musicDue;
    id _backTarget;
    SEL _backAction;
    NSString *_lastTime,*_fontChoice;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action;
- (void)open;
- (void)close;
- (void)tick:(NSDate *)now;
@end
