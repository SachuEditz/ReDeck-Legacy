#import "ReDeckAuth.h"
#import "DeckLyrics.h"
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>

static UIFont *PCDeckLyricFont(NSString *name,CGFloat size,BOOL bold) {
    UIFont *f=[UIFont fontWithName:name size:size];
    return f?f:(bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size]);
}
static void PCDeckLyricFit(UILabel *label,NSString *name,CGFloat size,CGFloat minimum,BOOL bold) {
    CGSize space=label.bounds.size;
    if(space.width<1 || space.height<1)return;
    for(CGFloat n=size;n>=minimum;n-=1){
        label.font=PCDeckLyricFont(name,n,bold);
        if([label sizeThatFits:CGSizeMake(space.width,CGFLOAT_MAX)].height<=space.height+1)break;
    }
}
static void PCDeckLyricPlace(UIView *v,CGRect r) {
    v.bounds=CGRectMake(0,0,r.size.width,r.size.height);
    v.center=CGPointMake(CGRectGetMidX(r),CGRectGetMidY(r));
}
static const CGFloat PCDeckLyricColors[4][3][3]={
    {{0.08,0.24,0.40},{0.09,0.43,0.52},{0.47,0.91,0.98}},
    {{0.36,0.12,0.21},{0.51,0.22,0.12},{1.00,0.70,0.49}},
    {{0.23,0.12,0.44},{0.34,0.10,0.33},{0.83,0.72,1.00}},
    {{0.07,0.28,0.21},{0.17,0.35,0.14},{0.69,0.94,0.66}}
};
static NSString *PCDeckLyricThemeName(NSUInteger i) {
    return [[NSArray arrayWithObjects:@"Ocean",@"Ember",@"Violet",@"Moss",nil] objectAtIndex:i%4];
}
static UIColor *PCDeckLyricAccent(NSUInteger i) {
    const CGFloat *c=PCDeckLyricColors[i%4][2];
    return [UIColor colorWithRed:c[0] green:c[1] blue:c[2] alpha:1];
}
static void PCDeckLyricRadial(CGContextRef ctx,CGColorSpaceRef cs,CGPoint center,CGFloat radius,const CGFloat *c) {
    CGFloat values[]={c[0],c[1],c[2],0.86,c[0],c[1],c[2],0.0};
    CGFloat stops[]={0,1};
    CGGradientRef g=CGGradientCreateWithColorComponents(cs,values,stops,2);
    if(g){CGContextDrawRadialGradient(ctx,g,center,0,center,radius,kCGGradientDrawsBeforeStartLocation);CGGradientRelease(g);}
}
@interface PCDeckLyricBackdrop : UIView { NSUInteger _palette; }
- (void)setPalette:(NSUInteger)p;
@end
@implementation PCDeckLyricBackdrop
- (id)initWithFrame:(CGRect)r {
    if((self=[super initWithFrame:r])){self.opaque=YES;_palette=(NSUInteger)-1;}
    return self;
}
- (void)setPalette:(NSUInteger)p {
    p%=4; if(_palette==p)return; _palette=p; [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx=UIGraphicsGetCurrentContext(); if(!ctx)return;
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    CGContextSetRGBFillColor(ctx,0.028,0.035,0.065,1); CGContextFillRect(ctx,self.bounds);
    CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB(); if(!cs)return;
    const CGFloat (*palette)[3]=PCDeckLyricColors[_palette%4];
    PCDeckLyricRadial(ctx,cs,CGPointMake(w*0.90,h*0.06),MAX(w,h)*0.85,palette[0]);
    PCDeckLyricRadial(ctx,cs,CGPointMake(w*0.07,h*0.86),MAX(w,h)*0.62,palette[1]);
    // A dark veil leaves the lyric text legible on all four palettes.
    CGFloat values[]={0.015,0.018,0.04,0.16,0.015,0.018,0.04,0.46};
    CGFloat stops[]={0,1};
    CGGradientRef g=CGGradientCreateWithColorComponents(cs,values,stops,2);
    if(g){CGContextDrawLinearGradient(ctx,g,CGPointZero,CGPointMake(w,h),0); CGGradientRelease(g);}
    CGColorSpaceRelease(cs);
}
@end

@interface PCDeckLyricGlow : UIView { NSUInteger _palette; }
- (void)setPalette:(NSUInteger)p;
@end
@implementation PCDeckLyricGlow
- (id)initWithFrame:(CGRect)r {
    if((self=[super initWithFrame:r])){
        self.opaque=NO; self.backgroundColor=[UIColor clearColor]; _palette=(NSUInteger)-1;
    }
    return self;
}
- (void)setPalette:(NSUInteger)p {
    p%=4; if(_palette==p)return; _palette=p; [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)r {
    CGContextRef ctx=UIGraphicsGetCurrentContext(); if(!ctx)return;
    CGContextClearRect(ctx,self.bounds);
    CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB(); if(!cs)return;
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    PCDeckLyricRadial(ctx,cs,CGPointMake(w*0.82,h*0.38),MAX(w,h)*0.58,PCDeckLyricColors[_palette%4][2]);
    CGColorSpaceRelease(cs);
}
@end

#define LYRIC_ACCENT [UIColor colorWithRed:0.67 green:0.78 blue:1 alpha:1]
#define LYRIC_MUTED [UIColor colorWithRed:0.42 green:0.46 blue:0.58 alpha:1]
static NSString *LyricString(id x) { return [x isKindOfClass:[NSString class]]?x:@""; }
static BOOL LyricBool(id x) { return [x respondsToSelector:@selector(boolValue)] && [x boolValue]; }
static NSString *LyricEscape(NSString *s) {
    NSMutableString *r=[NSMutableString string];
    const unsigned char *p=(const unsigned char *)[s UTF8String];
    for(;p && *p;p++)[r appendFormat:@"%%%02X",(unsigned int)*p];
    return r;
}
static NSString *LyricTime(double n) {
    NSInteger v=(NSInteger)MAX(0,n);
    return [NSString stringWithFormat:@"%ld:%02ld",(long)(v/60),(long)(v%60)];
}
static NSArray *LyricDemoLines(void) {
    // Original words written for this demonstration.
    NSArray *words=[NSArray arrayWithObjects:@"Through the quiet blue",@"A little light comes into view",@"One small step across the night",@"Morning colors fill the sky",@"A new day opens wide",nil];
    NSMutableArray *out=[NSMutableArray array];
    for(NSUInteger i=0;i<[words count];i++)[out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithUnsignedInteger:i*4500],@"ms",[words objectAtIndex:i],@"text",nil]];
    return out;
}
@interface DeckLyrics ()
- (BOOL)active;
- (void)frameTick:(NSTimer *)timer;
- (void)requestLyrics;
- (void)clearLines;
- (void)setDemoMode:(BOOL)demo;
- (void)showPosition:(double)p;
- (void)fitLyrics;
- (void)resetTransition;
- (void)applyTheme;
@end
@implementation DeckLyrics
- (UILabel *)label:(CGFloat)size color:(UIColor *)color {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor=[UIColor clearColor];
    l.font=PCDeckLyricFont(@"AvenirNext-Medium",size,NO); l.textColor=color;
    l.textAlignment=NSTextAlignmentLeft; l.numberOfLines=2;
    l.adjustsFontSizeToFitWidth=YES;
    [self addSubview:l]; return l;
}
- (UIButton *)button:(NSString *)name action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor=[UIColor colorWithWhite:1 alpha:0.08];
    b.layer.cornerRadius=8;
    [b setTitle:name forState:UIControlStateNormal]; [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:1 alpha:0.30] forState:UIControlStateDisabled];
    b.titleLabel.font=PCDeckLyricFont(@"AvenirNext-DemiBold",12,YES);
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside]; [self addSubview:b]; return b;
}
- (void)applyTheme {
    NSUInteger idx=_theme<0?(_demo?2:([_track hash]%4)):(NSUInteger)_theme;
    PCDeckLyricBackdrop *bg=(PCDeckLyricBackdrop *)_backdrop;
    [bg setPalette:idx]; [(PCDeckLyricGlow *)_ambient setPalette:idx];
    UIColor *accent=PCDeckLyricAccent(idx);
    _highlight.backgroundColor=accent; _bloom.backgroundColor=accent;
    _artist.textColor=accent; _elapsed.textColor=accent; _progress.progressTintColor=accent;
    _offsetLabel.textColor=accent;
    [_style setTitle:_theme<0?@"Auto":PCDeckLyricThemeName(idx) forState:UIControlStateNormal];
}
- (void)cycleStyle {
    _theme=(_theme+2)%5-1; [self applyTheme];
    [[NSUserDefaults standardUserDefaults] setInteger:_theme+1 forKey:@"PCDeckLyricsPalette"];
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action {
    if((self=[super initWithFrame:frame])){
        _backTarget=target; _backAction=action; _line=-2;
        _theme=[[NSUserDefaults standardUserDefaults] integerForKey:@"PCDeckLyricsPalette"]-1;
        if(_theme<-1 || _theme>3)_theme=-1;
        self.clipsToBounds=YES; self.backgroundColor=[UIColor blackColor];
        _backdrop=[[[PCDeckLyricBackdrop alloc] initWithFrame:self.bounds] autorelease];
        _backdrop.userInteractionEnabled=NO; _backdrop.contentMode=UIViewContentModeRedraw;
        [self addSubview:_backdrop];
        _ambient=[[[PCDeckLyricGlow alloc] initWithFrame:self.bounds] autorelease];
        _ambient.userInteractionEnabled=NO; _ambient.contentMode=UIViewContentModeRedraw; _ambient.alpha=0.10;
        [self addSubview:_ambient];
        _bloom=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _bloom.userInteractionEnabled=NO; _bloom.alpha=0.14; _bloom.layer.cornerRadius=2;
        [self addSubview:_bloom];
        _back=[self button:@"Back" action:@selector(back)];
        _demoButton=[self button:@"Demo" action:@selector(toggleDemo)];
        _syncButton=[self button:@"Sync" action:@selector(syncNow)];
        _style=[self button:@"Auto" action:@selector(cycleStyle)];
        _title=[self label:19 color:[UIColor whiteColor]];
        _title.font=PCDeckLyricFont(@"AvenirNext-DemiBold",17,YES);
        _title.numberOfLines=1; _artist=[self label:12 color:LYRIC_ACCENT]; _artist.numberOfLines=1;
        _previous=[self label:18 color:[UIColor colorWithWhite:1 alpha:0.33]];
        _highlight=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _highlight.userInteractionEnabled=NO; _highlight.layer.cornerRadius=2; [self addSubview:_highlight];
        _ghost=[self label:30 color:[UIColor whiteColor]]; _ghost.hidden=YES;
        _current=[self label:30 color:[UIColor whiteColor]];
        _next=[self label:18 color:[UIColor colorWithWhite:1 alpha:0.52]];
        for(UILabel *l in [NSArray arrayWithObjects:_previous,_current,_next,_ghost,nil]){
            l.numberOfLines=0; l.adjustsFontSizeToFitWidth=NO; l.lineBreakMode=NSLineBreakByWordWrapping;
        }
        _progress=[[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault] autorelease];
        _progress.trackTintColor=[UIColor colorWithWhite:1 alpha:0.15]; [self addSubview:_progress];
        _elapsed=[self label:11 color:LYRIC_ACCENT]; _status=[self label:11 color:[UIColor colorWithWhite:1 alpha:0.64]];
        _earlier=[self button:@"Earlier" action:@selector(earlier)];
        _later=[self button:@"Later" action:@selector(later)];
        _offsetLabel=[self label:11 color:LYRIC_ACCENT];
        _status.textAlignment=_elapsed.textAlignment=_offsetLabel.textAlignment=NSTextAlignmentCenter;
        _status.numberOfLines=1; _elapsed.numberOfLines=1; _offsetLabel.numberOfLines=1;
        [self applyTheme];
    }return self;
}
- (void)fitLyrics {
    BOOL wide=self.bounds.size.width>self.bounds.size.height;
    PCDeckLyricFit(_current,@"AvenirNext-DemiBold",wide?34:32,14,YES);
    PCDeckLyricFit(_previous,@"AvenirNext-Medium",wide?16:19,11,NO);
    PCDeckLyricFit(_next,@"AvenirNext-Medium",wide?19:22,11,NO);
}
- (void)resetTransition {
    ++_animationSerial;
    for(UIView *v in [NSArray arrayWithObjects:_current,_ghost,_previous,_next,_highlight,_bloom,_ambient,nil]){
        [v.layer removeAllAnimations]; v.transform=CGAffineTransformIdentity;
    }
    _current.alpha=_previous.alpha=_next.alpha=_highlight.alpha=1;
    _ghost.hidden=YES; _ghost.alpha=0; _ghost.text=@""; _bloom.alpha=0.14; _ambient.alpha=0.10;
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<=0 || h<=0)return;
    BOOL wide=w>h; BOOL changed=!CGSizeEqualToSize(_layoutSize,self.bounds.size);
    if(changed){[self resetTransition]; _layoutSize=self.bounds.size;}
    _backdrop.frame=self.bounds; PCDeckLyricPlace(_ambient,CGRectInset(self.bounds,-14,-14));
    CGFloat side=wide?22:18, gap=6, bw=(w-2*side-3*gap)/4;
    _back.frame=CGRectMake(side,5,bw,29); _demoButton.frame=CGRectMake(side+bw+gap,5,bw,29);
    _syncButton.frame=CGRectMake(side+2*(bw+gap),5,bw,29); _style.frame=CGRectMake(side+3*(bw+gap),5,bw,29);
    _title.frame=CGRectMake(side,39,w-2*side,22); _artist.frame=CGRectMake(side,61,w-2*side,16);
    CGFloat top=wide?80:97, bottom=h-(wide?49:79);
    CGFloat area=MAX(24,bottom-top), ph=area*.21, mh=area*.54;
    CGFloat left=side+12, width=MAX(1,w-left-side);
    // Use bounds and center rather than frame while a view has a transform.
    PCDeckLyricPlace(_previous,CGRectMake(left,top,width,ph));
    PCDeckLyricPlace(_current,CGRectMake(left,top+ph,width,mh));
    PCDeckLyricPlace(_ghost,CGRectMake(left,top+ph,width,mh));
    PCDeckLyricPlace(_next,CGRectMake(left,top+ph+mh,width,area-ph-mh));
    PCDeckLyricPlace(_highlight,CGRectMake(side,top+ph+8,3,MAX(3,mh-16)));
    PCDeckLyricPlace(_bloom,CGRectMake(side,h-48,MAX(1,w-2*side),2));
    _progress.hidden=wide; _elapsed.hidden=wide;
    _progress.frame=CGRectMake(side,h-71,w-2*side,7); _elapsed.frame=CGRectMake(side,h-63,w-2*side,16);
    _status.frame=CGRectMake(side,h-46,w-2*side,17);
    CGFloat small=(w-2*side-2*gap)/3;
    _earlier.frame=CGRectMake(side,h-27,small,24); _offsetLabel.frame=CGRectMake(side+small+gap,h-27,small,24);
    _later.frame=CGRectMake(side+2*(small+gap),h-27,small,24);
    if(changed)[self fitLyrics];
}
- (BOOL)active {
    return !self.hidden && self.window!=nil && [UIApplication sharedApplication].applicationState==UIApplicationStateActive;
}
- (void)open {
    self.hidden=NO; [self setDemoMode:NO];
    if(!_timer)_timer=[[NSTimer scheduledTimerWithTimeInterval:0.16 target:self selector:@selector(frameTick:) userInfo:nil repeats:YES] retain];
    [self frameTick:nil];
}
- (void)close {
    self.hidden=YES; _generation++; _busy=NO;
    [_timer invalidate]; [_timer release]; _timer=nil;
    [self clearLines];
}
- (void)back { [_backTarget performSelector:_backAction]; }
- (void)clearLines {
    [_lines release]; _lines=nil; [_revision release]; _revision=nil; [_track release]; _track=nil;
    _line=-2; _position=0; _duration=0; _offset=0; _playing=NO; _available=NO;
    [self resetTransition]; _current.text=@""; _previous.text=@""; _next.text=@""; _progress.progress=0; _elapsed.text=@"";
    _offsetLabel.text=@"0.0 s"; _earlier.enabled=_later.enabled=NO;
}
- (void)setDemoMode:(BOOL)demo {
    _generation++; _busy=NO; _demo=demo; [self clearLines];
    _anchor=[NSDate timeIntervalSinceReferenceDate]; _due=0;
    [_demoButton setTitle:demo?@"Live":@"Demo" forState:UIControlStateNormal];
    _syncButton.enabled=!demo;
    if(demo){
        _lines=[LyricDemoLines() copy]; _duration=22.5; _playing=YES; _available=YES;
        _title.text=@"Light in the quiet"; _artist.text=@"Original animation demo";
        _status.text=@"OFFLINE DEMO • no music playback"; _earlier.enabled=_later.enabled=YES;
    }else{
        _title.text=@"Now playing"; _artist.text=@"Waiting for Windows"; _status.text=@"Connecting…";
    }
    [self applyTheme]; [self setNeedsLayout];
}
- (void)toggleDemo { [self setDemoMode:!_demo]; if(!_demo)[self requestLyrics]; }
- (void)syncNow { if(!_demo && !_busy){[_revision release];_revision=nil;_due=0;[self requestLyrics];} }
- (void)earlier { _offset=MIN(8,_offset+0.5); _offsetLabel.text=[NSString stringWithFormat:@"%+.1f s",_offset]; }
- (void)later { _offset=MAX(-8,_offset-0.5); _offsetLabel.text=[NSString stringWithFormat:@"%+.1f s",_offset]; }
- (void)frameTick:(NSTimer *)timer {
    if(![self active])return;
    NSTimeInterval now=[NSDate timeIntervalSinceReferenceDate];
    if(!_demo && !_busy && now>=_due)[self requestLyrics];
    if(!_available)return;
    double p=_position+(_playing?MAX(0,now-_anchor):0);
    if(_demo && p>=_duration){_anchor=now;_position=0;p=0;_line=-2;}
    if(_duration>0)p=MIN(p,_duration);
    [self showPosition:p];
}
- (void)showPosition:(double)p {
    _progress.progress=_duration>0?MIN(1,MAX(0,p/_duration)):0;
    _elapsed.text=[NSString stringWithFormat:@"%@  /  %@",LyricTime(p),LyricTime(_duration)];
    if(![_lines count])return;
    double ms=(p+_offset)*1000;
    NSInteger lo=0,hi=(NSInteger)[_lines count]-1,index=-1;
    while(lo<=hi){NSInteger mid=(lo+hi)/2; double stamp=[[[_lines objectAtIndex:(NSUInteger)mid] objectForKey:@"ms"] doubleValue];
        if(stamp<=ms){index=mid;lo=mid+1;}else hi=mid-1;}
    if(index==_line)return;
    NSInteger old=_line; _line=index;
    NSString *current=index>=0?LyricString([[_lines objectAtIndex:(NSUInteger)index] objectForKey:@"text"]):@"Waiting for first line";
    if(![current length])current=@"♪";
    _previous.text=index>0?LyricString([[_lines objectAtIndex:(NSUInteger)(index-1)] objectForKey:@"text"]):@"";
    _next.text=(index+1<(NSInteger)[_lines count])?LyricString([[_lines objectAtIndex:(NSUInteger)(index+1)] objectForKey:@"text"]):@"";
    // Actual overlapping outgoing/incoming lines. Direction follows seeking.
    NSString *outgoing=[[_current.text copy] autorelease]; UIFont *oldFont=_current.font;
    [self resetTransition];
    NSUInteger serial=_animationSerial;
    CGFloat direction=old<index?1:-1;
    _ghost.text=outgoing; _ghost.font=oldFont;
    _ghost.hidden=![outgoing length] || old==-2;
    _ghost.alpha=_ghost.hidden?0:1;
    _current.text=current; [self fitLyrics];
    _current.transform=CGAffineTransformMake(0.94,0,0,0.94,0,26*direction);
    _current.alpha=0.10;
    _previous.transform=CGAffineTransformMakeTranslation(0,10*direction);
    _next.transform=CGAffineTransformMakeTranslation(0,16*direction);
    _previous.alpha=0.28; _next.alpha=0.22;
    _highlight.alpha=0.24; _bloom.alpha=0.65;
    _ambient.alpha=0.34; _ambient.transform=CGAffineTransformMakeTranslation(12*direction,6*direction);
    [UIView animateWithDuration:0.58 delay:0
        options:UIViewAnimationOptionCurveEaseOut|UIViewAnimationOptionAllowUserInteraction
        animations:^{
            _ghost.transform=CGAffineTransformMake(0.96,0,0,0.96,0,-30*direction); _ghost.alpha=0;
            _current.transform=CGAffineTransformIdentity; _current.alpha=1;
            _previous.transform=_next.transform=CGAffineTransformIdentity;
            _previous.alpha=_next.alpha=_highlight.alpha=1; _bloom.alpha=0.14;
            _ambient.alpha=0.10; _ambient.transform=CGAffineTransformIdentity;
        } completion:^(BOOL finished){
            if(serial==_animationSerial){_ghost.hidden=YES; _ghost.text=@"";}
        }];
}
- (void)requestLyrics {
    if(_busy || _demo || ![self active])return;
    _busy=YES; _due=[NSDate timeIntervalSinceReferenceDate]+2.5;
    NSUInteger generation=_generation;
    NSString *path=[NSString stringWithFormat:@"/api/music/lyrics?known=%@",LyricEscape(_revision?:@"")];
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:6];
    RDApplyAuth(r);
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        if(generation!=_generation)return;
        _busy=NO;
        if(![self active])return;
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=([data length]<1000000 && data)?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        if(error || code!=200 || ![d isKindOfClass:[NSDictionary class]]){
            [self clearLines]; _title.text=@"Lyrics service unavailable"; _artist.text=@"Lyrics available offline in Demo";
            _status.text=@"Start the Windows backend and USB tunnel"; _due=[NSDate timeIntervalSinceReferenceDate]+5; return;
        }
        if(!LyricBool([d objectForKey:@"available"])){
            [self clearLines]; _title.text=@"Nothing playing"; _artist.text=@"Open Spotify or Apple Music";
            _status.text=@"USB connected"; return;
        }
        NSString *track=LyricString([d objectForKey:@"track"]), *rev=LyricString([d objectForKey:@"revision"]);
        if(![_track isEqualToString:track]){
            [self clearLines]; _track=[track copy]; [self applyTheme];
        }
        _title.text=LyricString([d objectForKey:@"title"]); _artist.text=LyricString([d objectForKey:@"artist"]);
        _position=[[d objectForKey:@"position"] doubleValue]; _duration=[[d objectForKey:@"duration"] doubleValue];
        _playing=LyricBool([d objectForKey:@"playing"]); _anchor=[NSDate timeIntervalSinceReferenceDate]; _available=YES;
        if(LyricBool([d objectForKey:@"has_lyrics"])){
            if(![_revision isEqualToString:rev]){
                id rows=[d objectForKey:@"lines"];
                BOOL valid=[rows isKindOfClass:[NSArray class]] && [rows count]>0 && [rows count]<=600;
                BOOL demoRows=NO;
                if(valid)for(id row in rows){if(![row isKindOfClass:[NSDictionary class]] ||
                    ![[row objectForKey:@"ms"] isKindOfClass:[NSNumber class]] ||
                    ![[row objectForKey:@"text"] isKindOfClass:[NSString class]]){valid=NO;break;}
                    NSString *text=[row objectForKey:@"text"];
                    if([text isEqualToString:@"Timing demo • original text"] || [text isEqualToString:@"This is a sync test, not song lyrics"]){demoRows=YES;valid=NO;break;}
                }
                [_lines release]; _lines=valid?[rows copy]:nil;
                [_revision release]; _revision=valid?[rev copy]:nil; _line=-2;
                if(!valid){
                    [self resetTransition];_previous.text=@"";_current.text=demoRows?@"Timing test ignored":@"No valid timed lyrics";_next.text=@"Add a matching .lrc in the PC Lyrics folder";[self fitLyrics];
                }
            }
            _status.text=[_lines count]?(_playing?@"LOCAL TIMED LYRICS":@"PAUSED"):@"No valid song lyrics";
        }else{
            [_lines release];_lines=nil;[_revision release];_revision=nil;_line=-2;
            _previous.text=@"";_current.text=@"No timed lyrics";_next.text=@"Add a matching .lrc in the PC Lyrics folder";
            [self resetTransition]; [self fitLyrics];
            _status.text=LyricString([d objectForKey:@"message"]);
        }
        _earlier.enabled=_later.enabled=[_lines count]>0;
        [self showPosition:_position];
    }];
}
- (void)dealloc {
    [_timer invalidate];[_timer release];
    [_lines release];[_revision release];[_track release];[super dealloc];
}
@end
