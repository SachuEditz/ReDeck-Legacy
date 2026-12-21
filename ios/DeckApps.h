#import <UIKit/UIKit.h>
@interface DeckApps : UIView <UITableViewDataSource, UITableViewDelegate, UIAlertViewDelegate> {
    id _target; SEL _action;
    UIButton *_back, *_refresh;
    UILabel *_title, *_status;
    UIScrollView *_grid;
    UISegmentedControl *_tabs;
    UITableView *_table;
    NSArray *_taskRows;
    NSString *_windowID;
    UIAlertView *_alert;
    NSInteger _tab;
    NSArray *_apps;
    NSMutableArray *_buttons;
    BOOL _busy;
    NSUInteger _generation;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action;
- (void)open;
- (void)close;
@end
