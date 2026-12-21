#import <UIKit/UIKit.h>

@interface DeckLyrics : UIView {
    id _backTarget;
    SEL _backAction;
    UIButton *_back, *_demoButton, *_syncButton, *_earlier, *_later, *_style;
    UILabel *_title, *_artist, *_previous, *_current, *_next, *_status, *_elapsed, *_offsetLabel;
    UIView *_backdrop, *_ambient, *_bloom, *_highlight;
    UILabel *_ghost;
    NSInteger _theme;
    NSUInteger _animationSerial;
    CGSize _layoutSize;
    UIProgressView *_progress;
    NSArray *_lines;
    NSString *_revision, *_track;
    NSTimer *_timer;
    NSTimeInterval _anchor, _due;
    double _position, _duration, _offset;
    NSInteger _line;
    BOOL _demo, _busy, _playing, _available;
    NSUInteger _generation;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action;
- (void)open;
- (void)close;
@end
