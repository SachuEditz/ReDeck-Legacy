#import <UIKit/UIKit.h>

@interface DeckSpotify : UIView <UITableViewDataSource, UITableViewDelegate, UIAlertViewDelegate> {
    id _backTarget;
    SEL _backAction;
    UIButton *_back, *_refresh, *_shuffle, *_repeat, *_add, *_remove;
    UISlider *_seek;
    UILabel *_status, *_selection;
    UITableView *_table;
    NSArray *_rows;
    NSString *_stamp, *_trackKey, *_pending;
    NSDictionary *_supports, *_control;
    NSInteger _index;
    BOOL _busy, _refreshQueueAfterControls;
    NSUInteger _generation;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action;
- (void)open;
- (void)close;
@end
