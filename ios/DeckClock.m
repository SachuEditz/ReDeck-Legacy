#import "ReDeckAuth.h"
#import "DeckClock.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdint.h>

typedef struct { const char *name; uint32_t bg,deep,ink,accent; NSInteger kind; } ClockPalette;
// All artwork is original procedural Core Graphics geometry, no third-party art.
static const ClockPalette palettes[]={
 {"Minimal OLED",0x050508,0x050508,0xf4f5f6,0x9aa6b2,0},
 {"Retro Flip",0x111314,0x060708,0xf2eee8,0xe0b67b,1},
 {"Analog Slate",0x122a31,0x071317,0xecffff,0x73d9d6,2},
 {"Gaming HUD",0x15253a,0x080d16,0xdff7ff,0x66d8ed,3},
 {"Crimson Protocol",0x260b13,0x090409,0xffe2e3,0xff495c,4},
 {"Cyber Neon",0x281644,0x0b1028,0xe4faff,0x77f9ed,5},
 {"Terminal",0x0c2012,0x020a05,0x8efc92,0x45d66d,6},
 {"Overdrive",0x27282f,0x0b0b10,0xfff3e1,0xffa749,7},
 {"Strawberry Milk",0xffdfeb,0xfac4d9,0x8a365b,0xcc5b86,8},
 {"Cloud Nine",0xe5ebff,0xb9cbf6,0x485782,0x6678ba,9},
 {"Honey Bear",0xffe9c8,0xeac998,0x674226,0xa46a32,10},
 {"Sleepy Cat",0x332540,0x171626,0xf0defe,0xc4a9e8,11},
 {"Crimson Moon",0x341525,0x100912,0xffdee0,0xe46a81,12},
 {"Sakura Garden",0xffe5e7,0xf6c6d1,0x754555,0xb85e80,13},
 {"Starlit Sky",0x202e66,0x080d27,0xe0e9ff,0x97b6ff,14},
 {"Golden Hour",0xffd4a0,0x9f6379,0x512839,0x8b4859,15},
 {"Midnight Gold",0x151314,0x070707,0xf6d9a0,0xd0a45d,16},
 {"Paper",0xf2eee5,0xe4ded2,0x272625,0x746f62,17}
};
#define COUNT ((NSInteger)(sizeof(palettes)/sizeof(palettes[0])))
static UIColor *ClockColor(uint32_t hex,CGFloat a){return [UIColor colorWithRed:((hex>>16)&255)/255.0 green:((hex>>8)&255)/255.0 blue:(hex&255)/255.0 alpha:a];}
static NSString *ClockName(NSInteger i){return [NSString stringWithUTF8String:palettes[i].name];}
static NSString *ClockValue(id n){return [n isKindOfClass:[NSNumber class]]?[NSString stringWithFormat:@"%.0f%%",[n doubleValue]]:@"—";}
static NSDictionary *Dict(id d){return [d isKindOfClass:[NSDictionary class]]?d:nil;}
static NSString *Str(id s){return [s isKindOfClass:[NSString class]]?s:@"";}
static void Fill(CGContextRef c,uint32_t hex,CGFloat alpha){CGContextSetFillColorWithColor(c,ClockColor(hex,alpha).CGColor);}
static void Stroke(CGContextRef c,uint32_t hex,CGFloat alpha,CGFloat width){CGContextSetStrokeColorWithColor(c,ClockColor(hex,alpha).CGColor);CGContextSetLineWidth(c,width);}
static void Circle(CGContextRef c,CGFloat x,CGFloat y,CGFloat r,uint32_t hex,CGFloat alpha){Fill(c,hex,alpha);CGContextFillEllipseInRect(c,CGRectMake(x-r,y-r,2*r,2*r));}
static void Line(CGContextRef c,CGFloat x,CGFloat y,CGFloat x2,CGFloat y2){CGContextMoveToPoint(c,x,y);CGContextAddLineToPoint(c,x2,y2);}
static void Star(CGContextRef c,CGFloat x,CGFloat y,CGFloat r,uint32_t color,CGFloat alpha){
    Fill(c,color,alpha);CGContextBeginPath(c);CGContextMoveToPoint(c,x,y-r);CGContextAddLineToPoint(c,x+r*.25,y-r*.25);CGContextAddLineToPoint(c,x+r,y);CGContextAddLineToPoint(c,x+r*.25,y+r*.25);CGContextAddLineToPoint(c,x,y+r);CGContextAddLineToPoint(c,x-r*.25,y+r*.25);CGContextAddLineToPoint(c,x-r,y);CGContextAddLineToPoint(c,x-r*.25,y-r*.25);CGContextClosePath(c);CGContextFillPath(c);
}
static void Heart(CGContextRef c,CGFloat x,CGFloat y,CGFloat size,uint32_t color,CGFloat alpha){
    CGContextSaveGState(c);CGContextTranslateCTM(c,x,y);CGContextScaleCTM(c,size,size);Fill(c,color,alpha);
    CGContextBeginPath(c);CGContextMoveToPoint(c,0,.8);CGContextAddCurveToPoint(c,-1,-.05,-.55,-.85,0,-.38);CGContextAddCurveToPoint(c,.55,-.85,1,-.05,0,.8);CGContextClosePath(c);CGContextFillPath(c);CGContextRestoreGState(c);
}
static void Flower(CGContextRef c,CGFloat x,CGFloat y,CGFloat r,uint32_t color){
    for(int j=0;j<5;j++){CGFloat a=j*2*M_PI/5;Circle(c,x+cos(a)*r*.65,y+sin(a)*r*.65,r*.55,color,.68);}
    Circle(c,x,y,r*.25,0xfff2d6,.9);
}
static void Cloud(CGContextRef c,CGFloat x,CGFloat y,CGFloat s,uint32_t color,CGFloat alpha){
    Circle(c,x-s*.7,y,s*.45,color,alpha);Circle(c,x,y-s*.28,s*.66,color,alpha);Circle(c,x+s*.65,y,s*.5,color,alpha);
}
static void Mountain(CGContextRef c,CGFloat base,uint32_t color,CGFloat alpha,int seed){
    Fill(c,color,alpha); CGContextBeginPath(c);CGContextMoveToPoint(c,0,320);CGContextAddLineToPoint(c,0,base);
    for(int i=0;i<=12;i++){CGFloat x=i*40;CGFloat y=base-((i*53+seed*17)%76);CGContextAddLineToPoint(c,x,y);}
    CGContextAddLineToPoint(c,480,320);CGContextClosePath(c);CGContextFillPath(c);
}
// Small original mascot positioned away from the time.
static void Mascot(CGContextRef c,CGFloat x,CGFloat y,BOOL cat){
    CGContextSaveGState(c);CGContextTranslateCTM(c,x,y);
    uint32_t fur=cat?0xb5a0d6:0xc58d58,face=cat?0xe5d7ff:0xffe3b9;
    if(cat){
        Fill(c,fur,1);CGContextBeginPath(c);CGContextMoveToPoint(c,-31,-3);CGContextAddLineToPoint(c,-30,-40);CGContextAddLineToPoint(c,-4,-20);CGContextAddLineToPoint(c,4,-20);CGContextAddLineToPoint(c,30,-40);CGContextAddLineToPoint(c,31,-3);CGContextClosePath(c);CGContextFillPath(c);
    }else{Circle(c,-25,-23,13,fur,1);Circle(c,25,-23,13,fur,1);Circle(c,-25,-23,7,face,1);Circle(c,25,-23,7,face,1);}
    Fill(c,fur,1);CGContextFillEllipseInRect(c,CGRectMake(-35,-26,70,54));
    Fill(c,face,1);CGContextFillEllipseInRect(c,CGRectMake(-19,4,38,18));
    Stroke(c,0x45334d,.9,2.2);CGContextSetLineCap(c,kCGLineCapRound);
    // Curved sleeping eyes.
    CGContextMoveToPoint(c,-23,-4);CGContextAddQuadCurveToPoint(c,-16,3,-9,-4);
    CGContextMoveToPoint(c,9,-4);CGContextAddQuadCurveToPoint(c,16,3,23,-4);CGContextStrokePath(c);
    Circle(c,0,8,3,0x45334d,1);Stroke(c,0x45334d,1,1.8);Line(c,0,10,0,14);Line(c,0,14,-5,16);Line(c,0,14,5,16);CGContextStrokePath(c);
    Circle(c,-24,9,4,0xe58cab,.7);Circle(c,24,9,4,0xe58cab,.7);
    CGContextRestoreGState(c);
}
@interface PCClockArt : UIView { NSInteger _style; NSDate *_date; uint32_t _accent; }
- (void)setStyle:(NSInteger)style accent:(uint32_t)accent;
- (void)setClockDate:(NSDate *)date;
@end
@implementation PCClockArt
- (void)setStyle:(NSInteger)style accent:(uint32_t)accent{_style=style;_accent=accent;[self setNeedsDisplay];}
- (void)setClockDate:(NSDate *)date{if(_style==2){[_date release];_date=[date retain];[self setNeedsDisplay];}}
- (void)drawRect:(CGRect)rect{
    CGContextRef c=UIGraphicsGetCurrentContext();CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(!c||w<1||h<1)return;
    ClockPalette p=palettes[_style];uint32_t a=_accent;
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();CGFloat loc[2]={0,1};
    NSArray *colors=[NSArray arrayWithObjects:(id)ClockColor(p.bg,1).CGColor,(id)ClockColor(p.deep,1).CGColor,nil];
    CGGradientRef grad=CGGradientCreateWithColors(space,(CFArrayRef)colors,loc);
    CGContextDrawLinearGradient(c,grad,CGPointMake(0,0),CGPointMake(w,h),0);CGGradientRelease(grad);CGColorSpaceRelease(space);
    if(_style==0)return;
    CGContextSaveGState(c);CGContextScaleCTM(c,w/480.0,h/320.0);
    CGContextSetLineCap(c,kCGLineCapRound);
    switch(_style){
        case 1:
            Stroke(c,a,.10,1);CGContextStrokeRect(c,CGRectMake(18,57,444,206));break;
        case 2:break;
        case 3:case 4:case 5:case 6:case 7:{
            Stroke(c,a,.10,1);for(int x=0;x<480;x+=30)Line(c,x,0,x,320);for(int y=0;y<320;y+=30)Line(c,0,y,480,y);CGContextStrokePath(c);
            Stroke(c,a,.7,2);CGContextBeginPath(c);CGContextMoveToPoint(c,14,82);CGContextAddLineToPoint(c,14,53);CGContextAddLineToPoint(c,45,53);CGContextMoveToPoint(c,466,238);CGContextAddLineToPoint(c,466,267);CGContextAddLineToPoint(c,435,267);CGContextStrokePath(c);
            if(_style==5){Stroke(c,0xe660ff,.75,2);Line(c,12,60,148,60);Line(c,332,260,468,260);CGContextStrokePath(c);for(int i=0;i<9;i++){CGFloat x=i*60-20;Stroke(c,a,.18,1);Line(c,240,213,x,320);CGContextStrokePath(c);}}
            if(_style==6){Stroke(c,a,.08,.7);for(int y=0;y<320;y+=4)Line(c,0,y,480,y);CGContextStrokePath(c);}
            if(_style==7){for(int j=0;j<7;j++){Stroke(c,a,.38,3);Line(c,15+j*10,250,40+j*10,225);Line(c,405+j*10,70,430+j*10,45);CGContextStrokePath(c);}}
            if(_style==4){for(int j=0;j<3;j++){Stroke(c,a,.3,1);CGContextStrokeEllipseInRect(c,CGRectMake(395-j*8,69-j*8,45+j*16,45+j*16));}}
            break;}
        case 8:
            for(int i=0;i<9;i++){CGFloat x=20+(i*83)%440;CGFloat y=i%2?72+(i*13)%35:245+(i*9)%31;Heart(c,x,y,10+i%3*3,a,.36);}
            Flower(c,57,85,11,0xf18aaf);Flower(c,422,252,14,0xf18aaf);break;
        case 9:
            Circle(c,399,85,23,0xfff9d4,.9);Circle(c,409,77,22,p.bg,1);Cloud(c,60,82,27,0xffffff,.76);Cloud(c,425,257,38,0xffffff,.68);Cloud(c,45,268,22,0xffffff,.55);for(int j=0;j<12;j++)Star(c,28+(j*71)%432,65+(j*19)%38,3,a,.34);break;
        case 10:case 11:
            for(int i=0;i<8;i++){CGFloat x=22+(i*71)%440,y=i%2?75:250;Star(c,x,y,5,a,.38);}
            if(_style==11){Circle(c,412,77,17,0xf2dbad,.9);Circle(c,419,71,16,p.bg,1);}
            break;
        case 12:
            Circle(c,385,94,36,0xe34d63,.85);Circle(c,385,94,49,0xe34d63,.06);
            Mountain(c,303,0x50273f,.9,3);Mountain(c,323,0x180d20,1,5);
            Stroke(c,0x150b19,.9,2);for(int j=0;j<4;j++){CGFloat x=298+j*25,y=66+(j*13)%23;Line(c,x-5,y-3,x,y);Line(c,x,y,x+6,y-3);}CGContextStrokePath(c);break;
        case 13:
            Stroke(c,0x835569,.65,2);Line(c,0,48,91,83);Line(c,28,59,45,103);Line(c,57,70,101,58);Line(c,480,275,410,235);CGContextStrokePath(c);
            for(int i=0;i<15;i++){CGFloat x=17+(i*61)%446,y=i<8?65+(i*13)%25:237+(i*11)%30;Flower(c,x,y,5+i%4,0xe98ca8);}break;
        case 14:
            for(int i=0;i<41;i++){CGFloat x=8+(i*89)%465,y=52+(i*47)%216;if(i%4==0)Star(c,x,y,3,0xe1ecff,.8);else Circle(c,x,y,(i%3)*.4+.6,0xd4dbff,.6);}
            Stroke(c,0x93aeff,.45,1);Line(c,302,100,426,58);CGContextStrokePath(c);Stroke(c,0xe7efff,.8,2);Line(c,395,69,426,58);CGContextStrokePath(c);Mountain(c,320,0x171f45,.9,7);break;
        case 15:
            Circle(c,387,90,30,0xf7906f,.8);Mountain(c,306,0xb67c8f,.75,2);Mountain(c,326,0x64465d,.9,9);break;
        case 16:
            Stroke(c,a,.48,1);CGContextStrokeRect(c,CGRectMake(16,45,448,230));Stroke(c,a,.19,1);CGContextStrokeRect(c,CGRectMake(21,50,438,220));break;
        case 17:
            Stroke(c,a,.22,1);Line(c,35,65,445,65);Line(c,35,255,445,255);CGContextStrokePath(c);break;
    }
    CGContextRestoreGState(c);
    // Mascots and dial are drawn at uniform scale in either orientation.
    if(_style==10 || _style==11){
        CGFloat scale=MIN(w/480.0,h/320.0)*.82;
        CGContextSaveGState(c);CGContextTranslateCTM(c,w*.83,h*.25);CGContextScaleCTM(c,scale,scale);Mascot(c,0,0,_style==11);CGContextRestoreGState(c);
    }
    if(_style==2){
        CGFloat cx=w/2,cy=h*.435,r=MIN(w*.34,h*.265);Circle(c,cx,cy,r,a,.09);Stroke(c,a,.65,1.5);CGContextStrokeEllipseInRect(c,CGRectMake(cx-r,cy-r,2*r,2*r));
        for(int i=0;i<60;i++){CGFloat q=i*2*M_PI/60;CGFloat inner=r*(i%5==0?.83:.92);Stroke(c,p.ink,i%5==0?.9:.32,i%5==0?2:1);Line(c,cx+sin(q)*inner,cy-cos(q)*inner,cx+sin(q)*r*.96,cy-cos(q)*r*.96);CGContextStrokePath(c);}
        NSDateComponents *d=[[NSCalendar currentCalendar] components:NSHourCalendarUnit|NSMinuteCalendarUnit|NSSecondCalendarUnit fromDate:_date?:[NSDate date]];
        CGFloat angles[3]={(d.hour%12+d.minute/60.0)*M_PI/6,(d.minute+d.second/60.0)*M_PI/30,d.second*M_PI/30};
        CGFloat lens[3]={.49,.72,.81};
        for(int j=0;j<3;j++){Stroke(c,j==2?a:p.ink,1,j==0?4:j==1?2.5:1);Line(c,cx,cy,cx+sin(angles[j])*r*lens[j],cy-cos(angles[j])*r*lens[j]);CGContextStrokePath(c);}
        Circle(c,cx,cy,4,a,1);
    }
}
- (void)dealloc{[_date release];[super dealloc];}
@end

static NSArray *ClockFontOptions(void){
    NSArray *candidates=[NSArray arrayWithObjects:
        [NSArray arrayWithObjects:@"Theme", @"",nil],
        [NSArray arrayWithObjects:@"Modern", @"AvenirNext-DemiBold",nil],
        [NSArray arrayWithObjects:@"Thin", @"HelveticaNeue-UltraLight",nil],
        [NSArray arrayWithObjects:@"Handwritten", @"Noteworthy-Bold",nil],
        [NSArray arrayWithObjects:@"Chalkboard", @"ChalkboardSE-Regular",nil],
        [NSArray arrayWithObjects:@"Marker", @"MarkerFelt-Wide",nil],
        [NSArray arrayWithObjects:@"Cursive", @"SnellRoundhand-Bold",nil],
        [NSArray arrayWithObjects:@"Signature", @"BradleyHandITCTT-Bold",nil],
        [NSArray arrayWithObjects:@"Calligraphy", @"Zapfino",nil],
        [NSArray arrayWithObjects:@"Classic", @"Georgia-Bold",nil],
        [NSArray arrayWithObjects:@"Elegant", @"Baskerville",nil],
        [NSArray arrayWithObjects:@"Condensed", @"HelveticaNeue-CondensedBlack",nil],
        [NSArray arrayWithObjects:@"Terminal", @"Menlo-Bold",nil],
        [NSArray arrayWithObjects:@"Typewriter", @"Courier-Bold",nil],nil];
    NSMutableArray *valid=[NSMutableArray array];
    for(NSArray *row in candidates){
        NSString *font=[row objectAtIndex:1];
        if(![font length]||[UIFont fontWithName:font size:20])[valid addObject:row];
    }
    return valid;
}
static NSString *ThemeFont(NSInteger theme){
    switch(theme){
        case 3:case 4:case 7:return @"HelveticaNeue-CondensedBlack";
        case 6:return @"Menlo-Bold";
        case 8:case 10:return @"Noteworthy-Bold";
        case 9:case 11:return @"ChalkboardSE-Regular";
        case 12:case 14:return @"Baskerville";
        case 13:return @"SnellRoundhand-Bold";
        case 15:case 16:return @"Georgia";
        case 17:return @"HelveticaNeue-Light";
        default:return @"AvenirNext-DemiBold";
    }
}
@interface DeckClock ()
- (void)applyTheme;
- (void)refreshOptions;
- (void)showGallery;
- (void)hideGallery;
- (void)previous;
- (void)next;
- (void)toggleChrome;
- (void)toggleSeconds;
- (void)toggleMotion;
- (void)toggleMusic;
- (void)cycleAccent;
- (void)cycleFont;
- (NSUInteger)fontIndex;
- (void)save;
- (UIFont *)clockFont:(CGFloat)size;
- (void)back;
- (BOOL)gaming;
- (void)updateMeters:(NSDictionary *)metrics;
- (void)requestMetrics;
- (void)requestSong;
- (void)applyChrome;
- (void)startMotion;
@end
@implementation DeckClock
- (UILabel *)label:(CGFloat)size bold:(BOOL)bold{
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];l.backgroundColor=[UIColor clearColor];l.textColor=[UIColor whiteColor];l.textAlignment=NSTextAlignmentCenter;
    UIFont *f=[UIFont fontWithName:bold?@"AvenirNext-DemiBold":@"AvenirNext-Medium" size:size];l.font=f?:[UIFont systemFontOfSize:size];l.adjustsFontSizeToFitWidth=YES;l.minimumScaleFactor=.44;l.userInteractionEnabled=NO;return l;
}
- (UIButton *)button:(NSString *)title action:(SEL)action{
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.layer.cornerRadius=9;b.titleLabel.font=[UIFont boldSystemFontOfSize:12];b.titleLabel.adjustsFontSizeToFitWidth=YES;b.titleLabel.minimumScaleFactor=.65;
    [b setTitle:title forState:UIControlStateNormal];[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];return b;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action{
    if((self=[super initWithFrame:frame])){
        _backTarget=target;_backAction=action;self.clipsToBounds=YES;self.backgroundColor=[UIColor blackColor];self.hidden=YES;
        NSUserDefaults *d=[NSUserDefaults standardUserDefaults];_theme=[d integerForKey:@"Clock380Theme"];if(_theme<0||_theme>=COUNT)_theme=0;
        _accent=[d integerForKey:@"Clock380Accent"];if(_accent<0||_accent>4)_accent=0;
        _fontOptions=[ClockFontOptions() copy];_fontChoice=[@"" copy];
        NSString *saved=Str([d objectForKey:@"Clock381Font"]);
        for(NSArray *row in _fontOptions)if([[row objectAtIndex:1] isEqualToString:saved]){[_fontChoice release];_fontChoice=[saved copy];break;}
        _seconds=[d boolForKey:@"Clock380Seconds"];_motion=![d objectForKey:@"Clock380Motion"]||[d boolForKey:@"Clock380Motion"];_music=[d boolForKey:@"Clock380Music"];_chrome=YES;
        _art=[[[PCClockArt alloc] initWithFrame:CGRectZero] autorelease];_art.contentMode=UIViewContentModeRedraw;_art.userInteractionEnabled=NO;[self addSubview:_art];
        _spark=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_spark.userInteractionEnabled=NO;_spark.clipsToBounds=YES;[self addSubview:_spark];
        _flipPanel=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_flipPanel.userInteractionEnabled=NO;[self addSubview:_flipPanel];
        _flipLeft=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_flipRight=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_flipThird=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        for(UIView *v in [NSArray arrayWithObjects:_flipLeft,_flipRight,_flipThird,nil]){v.layer.cornerRadius=10;v.backgroundColor=ClockColor(0x24262b,1);v.clipsToBounds=YES;v.layer.borderColor=ClockColor(0x42444a,1).CGColor;v.layer.borderWidth=1;[_flipPanel addSubview:v];}
        _flipHour=[self label:75 bold:YES];_flipMinute=[self label:75 bold:YES];_flipSecond=[self label:65 bold:YES];
        [_flipLeft addSubview:_flipHour];[_flipRight addSubview:_flipMinute];[_flipThird addSubview:_flipSecond];
        _flipLineLeft=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_flipLineRight=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _flipLineThird=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _flipLineLeft.backgroundColor=_flipLineRight.backgroundColor=_flipLineThird.backgroundColor=ClockColor(0x08090b,.65);
        [_flipLeft addSubview:_flipLineLeft];[_flipRight addSubview:_flipLineRight];[_flipThird addSubview:_flipLineThird];
        _time=[self label:78 bold:YES];_ampm=[self label:16 bold:YES];_date=[self label:15 bold:NO];_name=[self label:11 bold:YES];_status=[self label:10 bold:YES];_song=[self label:12 bold:NO];
        for(UILabel *l in [NSArray arrayWithObjects:_time,_ampm,_date,_name,_status,_song,nil])[self addSubview:l];
        NSMutableArray *v=[NSMutableArray array],*names=[NSMutableArray array],*tracks=[NSMutableArray array],*fills=[NSMutableArray array];
        for(NSString *s in [NSArray arrayWithObjects:@"CPU",@"GPU",@"RAM",nil]){
            UILabel *n=[self label:11 bold:YES];n.text=s;[self addSubview:n];[names addObject:n];
            UILabel *l=[self label:21 bold:YES];l.text=@"—";[self addSubview:l];[v addObject:l];
            UIView *track=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];track.layer.cornerRadius=2;track.clipsToBounds=YES;[self addSubview:track];[tracks addObject:track];
            UIView *fill=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];fill.layer.cornerRadius=2;[track addSubview:fill];[fills addObject:fill];
        }
        _meters=[v copy];_meterNames=[names copy];_meterTracks=[tracks copy];_meterFills=[fills copy];
        _home=[self button:@"‹ Home" action:@selector(back)];_themes=[self button:@"Themes" action:@selector(showGallery)];_prev=[self button:@"‹" action:@selector(previous)];_next=[self button:@"›" action:@selector(next)];
        for(UIButton *b in [NSArray arrayWithObjects:_home,_themes,_prev,_next,nil])[self addSubview:b];
        _gallery=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];_gallery.backgroundColor=ClockColor(0x171b24,1);_gallery.hidden=YES;[self addSubview:_gallery];
        _done=[self button:@"Done" action:@selector(hideGallery)];_secondsButton=[self button:@"" action:@selector(toggleSeconds)];_motionButton=[self button:@"" action:@selector(toggleMotion)];_musicButton=[self button:@"" action:@selector(toggleMusic)];_accentButton=[self button:@"" action:@selector(cycleAccent)];_fontButton=[self button:@"" action:@selector(cycleFont)];_fontPreview=[self label:23 bold:YES];_fontPreview.text=@"12:48";[_gallery addSubview:_fontPreview];
        for(UIButton *b in [NSArray arrayWithObjects:_done,_secondsButton,_motionButton,_musicButton,_accentButton,_fontButton,nil]){[b setTitleColor:ClockColor(0xe8f1ff,1) forState:UIControlStateNormal];b.backgroundColor=ClockColor(0x303b4c,1);[_gallery addSubview:b];}
        _table=[[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];_table.rowHeight=38;_table.backgroundColor=_gallery.backgroundColor;_table.separatorColor=ClockColor(0x313943,1);_table.delegate=self;_table.dataSource=self;[_gallery addSubview:_table];
        _shortTime=[[NSDateFormatter alloc] init];_longTime=[[NSDateFormatter alloc] init];_period=[[NSDateFormatter alloc] init];_dateFormat=[[NSDateFormatter alloc] init];
        NSLocale *locale=[[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease];
        for(NSDateFormatter *f in [NSArray arrayWithObjects:_shortTime,_longTime,_period,_dateFormat,nil])[f setLocale:locale];
        [_shortTime setDateFormat:@"h:mm"];[_longTime setDateFormat:@"h:mm:ss"];[_period setDateFormat:@"a"];[_dateFormat setDateFormat:@"EEEE, MMMM d"];
        UITapGestureRecognizer *tap=[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleChrome)] autorelease];
        // Keep button taps and table selections independent of background gestures.
        tap.cancelsTouchesInView=NO;[self addGestureRecognizer:tap];tap.delegate=(id<UIGestureRecognizerDelegate>)self;
        UISwipeGestureRecognizer *left=[[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(next)] autorelease];left.direction=UISwipeGestureRecognizerDirectionLeft;left.delegate=(id<UIGestureRecognizerDelegate>)self;[self addGestureRecognizer:left];
        UISwipeGestureRecognizer *right=[[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(previous)] autorelease];right.direction=UISwipeGestureRecognizerDirectionRight;right.delegate=(id<UIGestureRecognizerDelegate>)self;[self addGestureRecognizer:right];
        [self applyTheme];
    }return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch{
    if(!_gallery.hidden)return NO;
    for(UIView *v=touch.view;v&&v!=self;v=v.superview)if([v isKindOfClass:[UIControl class]])return NO;
    return YES;
}
- (BOOL)gaming{return _theme==3||_theme==4||_theme==7;}
- (uint32_t)accentHex{
    static const uint32_t colors[]={0,0x65ddec,0xb68bfa,0xffa354,0xef739e};
    return _accent?colors[_accent]:palettes[_theme].accent;
}
- (UIFont *)clockFont:(CGFloat)size{
    NSString *name=[_fontChoice length]?_fontChoice:ThemeFont(_theme);
    UIFont *font=[UIFont fontWithName:name size:size];
    return font?:([UIFont fontWithName:@"AvenirNext-DemiBold" size:size]?:[UIFont boldSystemFontOfSize:size]);
}
- (NSUInteger)fontIndex{
    for(NSUInteger i=0;i<[_fontOptions count];i++)if([[[_fontOptions objectAtIndex:i] objectAtIndex:1] isEqualToString:_fontChoice])return i;
    return 0;
}
- (void)cycleFont{
    NSUInteger i=([self fontIndex]+1)%[_fontOptions count];NSString *name=[[_fontOptions objectAtIndex:i] objectAtIndex:1];[_fontChoice release];_fontChoice=[name copy];
    [self save];[self refreshOptions];[self setNeedsLayout];
}
- (void)refreshOptions{
    [_secondsButton setTitle:_seconds?@"Seconds: On":@"Seconds: Off" forState:UIControlStateNormal];
    [_motionButton setTitle:_motion?@"Motion: On":@"Motion: Off" forState:UIControlStateNormal];
    [_musicButton setTitle:_music?@"Music: On":@"Music: Off" forState:UIControlStateNormal];
    NSArray *names=[NSArray arrayWithObjects:@"Theme",@"Cyan",@"Violet",@"Amber",@"Rose",nil];
    [_accentButton setTitle:[@"Accent: " stringByAppendingString:[names objectAtIndex:_accent]] forState:UIControlStateNormal];
    [_fontButton setTitle:[@"Font: " stringByAppendingString:[[_fontOptions objectAtIndex:[self fontIndex]] objectAtIndex:0]] forState:UIControlStateNormal];
    _fontPreview.font=[self clockFont:23];
}
- (void)save{
    NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setInteger:_theme forKey:@"Clock380Theme"];[d setInteger:_accent forKey:@"Clock380Accent"];[d setObject:_fontChoice forKey:@"Clock381Font"];
    [d setBool:_seconds forKey:@"Clock380Seconds"];[d setBool:_motion forKey:@"Clock380Motion"];[d setBool:_music forKey:@"Clock380Music"];
}
- (void)applyTheme{
    ClockPalette p=palettes[_theme];uint32_t a=[self accentHex];BOOL light=_theme==8||_theme==9||_theme==10||_theme==13||_theme==15||_theme==17;
    [_art setStyle:_theme accent:a];
    _time.textColor=ClockColor(_theme==6?a:p.ink,1);
    _date.textColor=ClockColor(p.ink,.85);_ampm.textColor=ClockColor(p.ink,.9);_name.textColor=ClockColor(p.ink,.7);_status.textColor=ClockColor(p.ink,.7);_song.textColor=ClockColor(p.ink,.88);
    _name.text=ClockName(_theme);_status.text=@"";
    for(UIButton *b in [NSArray arrayWithObjects:_home,_themes,_prev,_next,nil]){
        b.backgroundColor=ClockColor(light?0xffffff:0x303342,light?.55:.75);[b setTitleColor:ClockColor(p.ink,1) forState:UIControlStateNormal];
    }
    for(NSUInteger i=0;i<[_meters count];i++){
        UILabel *n=[_meterNames objectAtIndex:i],*v=[_meters objectAtIndex:i];UIView *t=[_meterTracks objectAtIndex:i],*f=[_meterFills objectAtIndex:i];
        n.textColor=ClockColor(p.ink,.8);v.textColor=ClockColor(p.ink,1);t.backgroundColor=ClockColor(p.ink,.13);f.backgroundColor=ClockColor(a,1);
    }
    _flipPanel.hidden=_theme!=1;_time.hidden=_theme==1;_ampm.hidden=_theme==2;[self startMotion];
    [_lastTime release];_lastTime=nil;_generation++;_metricsDue=_musicDue=0;[self updateMeters:nil];_song.text=@"";
    [self refreshOptions];[self applyChrome];[self setNeedsLayout];[self save];
    if(!self.hidden)[self tick:[NSDate date]];
}
- (void)startMotion{
    [_spark.layer removeAllAnimations];
    for(CALayer *layer in [[[_spark.layer sublayers] copy] autorelease])[layer removeFromSuperlayer];
    _spark.hidden=self.hidden||!_motion||_theme==0||_theme==1||_theme==2||_theme==17||!_gallery.hidden;
    if(_spark.hidden)return;
    // Four tiny compositor-driven accents, only at the edges of the clock.
    uint32_t a=[self accentHex];
    for(int i=0;i<4;i++){
        CAShapeLayer *particle=[CAShapeLayer layer];particle.bounds=CGRectMake(0,0,12,12);particle.fillColor=ClockColor(a,.7).CGColor;
        UIBezierPath *path=[UIBezierPath bezierPath];
        if(_theme==8){[path moveToPoint:CGPointMake(6,11)];[path addCurveToPoint:CGPointMake(6,3) controlPoint1:CGPointMake(-7,2) controlPoint2:CGPointMake(2,-2)];[path addCurveToPoint:CGPointMake(6,11) controlPoint1:CGPointMake(10,-2) controlPoint2:CGPointMake(19,2)];[path closePath];}
        else if(_theme==13){[path moveToPoint:CGPointMake(6,0)];[path addQuadCurveToPoint:CGPointMake(6,12) controlPoint:CGPointMake(17,3)];[path addQuadCurveToPoint:CGPointMake(6,0) controlPoint:CGPointMake(-5,9)];[path closePath];}
        else{[path moveToPoint:CGPointMake(6,0)];[path addLineToPoint:CGPointMake(8,4)];[path addLineToPoint:CGPointMake(12,6)];[path addLineToPoint:CGPointMake(8,8)];[path addLineToPoint:CGPointMake(6,12)];[path addLineToPoint:CGPointMake(4,8)];[path addLineToPoint:CGPointMake(0,6)];[path addLineToPoint:CGPointMake(4,4)];[path closePath];}
        particle.path=path.CGPath;[_spark.layer addSublayer:particle];
        CABasicAnimation *pulse=[CABasicAnimation animationWithKeyPath:@"opacity"];pulse.fromValue=[NSNumber numberWithFloat:.15];pulse.toValue=[NSNumber numberWithFloat:.85];pulse.duration=2.0+i*.4;pulse.autoreverses=YES;pulse.repeatCount=HUGE_VALF;[particle addAnimation:pulse forKey:@"pulse"];
        CABasicAnimation *drift=[CABasicAnimation animationWithKeyPath:@"transform.translation.y"];drift.fromValue=[NSNumber numberWithFloat:-9];drift.toValue=[NSNumber numberWithFloat:9];drift.duration=3.0+i*.6;drift.autoreverses=YES;drift.repeatCount=HUGE_VALF;[particle addAnimation:drift forKey:@"drift"];
    }
    [self setNeedsLayout];
}
- (void)applyChrome{
    BOOL hidden=!_chrome||!_gallery.hidden;
    _home.hidden=_themes.hidden=_prev.hidden=_next.hidden=_name.hidden=hidden;
    BOOL game=[self gaming];_status.hidden=!game;_song.hidden=!_music;
    for(NSUInteger i=0;i<[_meters count];i++){
        [[_meters objectAtIndex:i] setHidden:!game];[[_meterNames objectAtIndex:i] setHidden:!game];[[_meterTracks objectAtIndex:i] setHidden:!game];
    }
}
- (void)open{self.hidden=NO;_chrome=YES;_gallery.hidden=YES;[self applyTheme];}
- (void)close{self.hidden=YES;_generation++;_gallery.hidden=YES;[_spark.layer removeAllAnimations];for(CALayer *layer in [_spark.layer sublayers])[layer removeAllAnimations];_spark.hidden=YES;[_time.layer removeAllAnimations];for(UILabel *l in [NSArray arrayWithObjects:_flipHour,_flipMinute,_flipSecond,nil])[l.layer removeAllAnimations];}
- (void)back{if(_backTarget)[_backTarget performSelector:_backAction];}
- (void)toggleChrome{if(!_gallery.hidden)return;_chrome=!_chrome;[self applyChrome];}
- (void)change:(NSInteger)delta{if(!_gallery.hidden)return;_theme=(_theme+delta+COUNT)%COUNT;[self applyTheme];}
- (void)previous{[self change:-1];}
- (void)next{[self change:1];}
- (void)showGallery{_gallery.hidden=NO;[self bringSubviewToFront:_gallery];[self applyChrome];[self startMotion];[_table reloadData];[_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:_theme inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];}
- (void)hideGallery{_gallery.hidden=YES;_chrome=YES;[self applyChrome];[self startMotion];}
- (void)toggleSeconds{_seconds=!_seconds;[self save];[self refreshOptions];[self setNeedsLayout];}
- (void)toggleMotion{_motion=!_motion;[self save];[self refreshOptions];[self startMotion];}
- (void)toggleMusic{_music=!_music;_musicDue=0;_generation++;_song.text=@"";[self save];[self refreshOptions];[self applyChrome];[self setNeedsLayout];}
- (void)cycleAccent{_accent=(_accent+1)%5;[self applyTheme];[_table reloadData];}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return COUNT;}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)ip{
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"ClockTheme"];
    if(!cell){cell=[[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"ClockTheme"] autorelease];
        UIView *swatch=[[[UIView alloc] initWithFrame:CGRectMake(10,7,28,24)] autorelease];swatch.tag=810;swatch.layer.cornerRadius=7;swatch.layer.borderWidth=2;[cell.contentView addSubview:swatch];
        UILabel *name=[self label:15 bold:YES];name.tag=811;name.textAlignment=NSTextAlignmentLeft;name.frame=CGRectMake(49,0,240,38);name.autoresizingMask=UIViewAutoresizingFlexibleWidth;[cell.contentView addSubview:name];
    }
    NSInteger i=ip.row;UIView *s=[cell.contentView viewWithTag:810];s.backgroundColor=ClockColor(palettes[i].bg,1);s.layer.borderColor=ClockColor(palettes[i].accent,1).CGColor;
    UILabel *n=(UILabel *)[cell.contentView viewWithTag:811];n.text=ClockName(i);n.textColor=ClockColor(0xe5edf8,1);cell.backgroundColor=ClockColor(i==_theme?0x35465e:0x1d2430,1);cell.accessoryType=i==_theme?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)ip{_theme=ip.row;[self hideGallery];[self applyTheme];}
- (void)updateMeters:(NSDictionary *)m{
    NSDictionary *cpu=Dict([m objectForKey:@"cpu"]),*gpu=Dict([m objectForKey:@"gpu"]),*ram=Dict([m objectForKey:@"ram"]);
    NSArray *vals=[NSArray arrayWithObjects:[cpu objectForKey:@"load"]?:[NSNull null],[gpu objectForKey:@"load"]?:[NSNull null],[ram objectForKey:@"load"]?:[NSNull null],nil];
    for(NSUInteger i=0;i<3;i++){id n=[vals objectAtIndex:i];UILabel *v=[_meters objectAtIndex:i];v.text=ClockValue(n);UIView *t=[_meterTracks objectAtIndex:i],*f=[_meterFills objectAtIndex:i];CGFloat fraction=[n isKindOfClass:[NSNumber class]]?MIN(1,MAX(0,[n floatValue]/100)):0;f.tag=(NSInteger)(fraction*1000);f.frame=CGRectMake(0,0,t.bounds.size.width*fraction,4);}
    _status.text=m?@"PC connected":@"Offline · local clock";
}
- (void)requestMetrics{
    if(_metricsBusy)return;_metricsBusy=YES;NSInteger gen=_generation;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:18780/api/stats?gpu_mode=both"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:6];RDApplyAuth(r);
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *resp,NSData *data,NSError *err){
        _metricsBusy=NO;if(gen!=_generation||self.hidden||![self gaming])return;
        NSInteger code=[resp isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)resp statusCode]:0;
        NSDictionary *m=(!err&&code==200&&data.length<100000&&data)?Dict([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]):nil;
        [self updateMeters:m];
    }];
}
- (void)requestSong{
    if(_musicBusy)return;_musicBusy=YES;NSInteger gen=_generation;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:18780/api/music"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:6];RDApplyAuth(r);
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *resp,NSData *data,NSError *err){
        _musicBusy=NO;if(gen!=_generation||self.hidden||!_music)return;
        NSInteger code=[resp isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)resp statusCode]:0;
        NSDictionary *m=(!err&&code==200&&data.length<100000&&data)?Dict([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]):nil;
        NSString *title=Str([m objectForKey:@"title"]),*artist=Str([m objectForKey:@"artist"]);
        _song.text=title.length?(artist.length?[NSString stringWithFormat:@"♫ %@  ·  %@",title,artist]:[NSString stringWithFormat:@"♫ %@",title]):@"";
    }];
}
- (void)updateFlip:(UILabel *)label text:(NSString *)value{
    if([label.text isEqualToString:value])return;
    if(_motion&&[label.text length]&&_gallery.hidden){
        CATransition *roll=[CATransition animation];roll.type=kCATransitionPush;roll.subtype=kCATransitionFromTop;roll.duration=.25;[label.layer addAnimation:roll forKey:@"roll"];
    }
    label.text=value;
}
- (void)tick:(NSDate *)now{
    if(self.hidden||[UIApplication sharedApplication].applicationState!=UIApplicationStateActive)return;
    NSString *time=[(_seconds&&_theme!=2?_longTime:_shortTime) stringFromDate:now];
    if(_theme==2)time=[NSString stringWithFormat:@"%@ %@",time,[_period stringFromDate:now]];
    if(![_lastTime isEqualToString:time]){
        _time.text=time;
        if(_theme==1){
            NSArray *parts=[time componentsSeparatedByString:@":"];
            if([parts count]>=2){
                [self updateFlip:_flipHour text:[NSString stringWithFormat:@"%02ld",(long)[[parts objectAtIndex:0] integerValue]]];
                [self updateFlip:_flipMinute text:[parts objectAtIndex:1]];
                if([parts count]==3)[self updateFlip:_flipSecond text:[parts objectAtIndex:2]];
            }
        }
        [_lastTime release];_lastTime=[time copy];
    }
    _ampm.text=[_period stringFromDate:now];_date.text=[_dateFormat stringFromDate:now];[_art setClockDate:now];
    if(!_gallery.hidden)return;
    NSTimeInterval t=[NSDate timeIntervalSinceReferenceDate];
    if([self gaming]&&!_metricsBusy&&t>=_metricsDue){_metricsDue=t+4;[self requestMetrics];}
    if(_music&&!_musicBusy&&t>=_musicDue){_musicDue=t+5;[self requestSong];}
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;if(w<1||h<1)return;
    BOOL wide=w>h,game=[self gaming],analog=_theme==2;_art.frame=self.bounds;
    _spark.frame=self.bounds;
    NSUInteger particleIndex=0;
    for(CALayer *particle in [_spark.layer sublayers]){
        [CATransaction begin];[CATransaction setDisableActions:YES];
        particle.position=CGPointMake(w*(particleIndex%2?.91:.09),h*(particleIndex<2?.23:.74));
        [CATransaction commit];particleIndex++;
    }
    _home.frame=CGRectMake(10,8,76,32);_themes.frame=CGRectMake(w-90,8,80,32);
    _prev.frame=CGRectMake(10,h-44,44,34);_next.frame=CGRectMake(w-54,h-44,44,34);_name.frame=CGRectMake(58,h-43,w-116,33);
    CGFloat center=h*(game?.38:.46),digitSize=wide?82:68;
    if(_theme==1)digitSize=wide?75:62;if(_theme==6)digitSize=wide?72:59;if(_seconds)digitSize*=.80;
    _time.font=[self clockFont:digitSize];
    CGFloat panelW=MIN(w-34,wide?375:285),panelH=wide?86:79;
    _flipPanel.frame=CGRectMake((w-panelW)/2,center-panelH/2,panelW,panelH);
    NSInteger groups=_seconds?3:2;CGFloat cardW=(panelW-(groups-1)*8)/groups;
    _flipLeft.frame=CGRectMake(0,0,cardW,panelH);_flipRight.frame=CGRectMake(cardW+8,0,cardW,panelH);_flipThird.frame=CGRectMake(2*(cardW+8),0,cardW,panelH);_flipThird.hidden=!_seconds;
    CGFloat flipSize=MIN(panelH*.88,cardW*.72);
    for(UILabel *l in [NSArray arrayWithObjects:_flipHour,_flipMinute,_flipSecond,nil]){l.font=[self clockFont:flipSize];l.frame=CGRectMake(5,0,cardW-10,panelH);}
    _flipLineLeft.frame=_flipLineRight.frame=_flipLineThird.frame=CGRectMake(0,panelH/2,cardW,1);
    CGFloat timeW=_theme==1?panelW-12:w-28;
    _time.frame=CGRectMake((w-timeW)/2,center-43,timeW,86);
    _ampm.frame=CGRectMake(10,center+46,w-20,20);_date.frame=CGRectMake(12,center+67,w-24,21);
    if(analog){
        _time.font=[self clockFont:20];_time.frame=CGRectMake(10,h*.71,w-20,24);
        _date.frame=CGRectMake(12,h*.71+24,w-24,18);
    }
    if(game){
        CGFloat start=wide?h*.645:h*.64,mw=(w-50)/3;
        _date.frame=CGRectMake(10,center+58,w-20,14);_ampm.frame=CGRectMake(10,center+42,w-20,16);
        for(NSUInteger i=0;i<3;i++){CGFloat x=20+i*(mw+5);
            [[_meterNames objectAtIndex:i] setFrame:CGRectMake(x,start,mw,13)];
            [[_meters objectAtIndex:i] setFrame:CGRectMake(x,start+13,mw,27)];
            UIView *t=[_meterTracks objectAtIndex:i],*fill=[_meterFills objectAtIndex:i];t.frame=CGRectMake(x+6,start+42,mw-12,4);fill.frame=CGRectMake(0,0,t.bounds.size.width*fill.tag/1000.0,4);
        }
        _status.frame=CGRectMake(10,start+48,w-20,15);
    }
    // Reserve a dedicated song row; never cover the time, meter or bottom controls.
    if(analog){_song.frame=CGRectMake(20,42,w-40,18);}
    else if(game){_song.frame=CGRectMake(15,44,w-30,18);}
    else{_song.frame=CGRectMake(15,MIN(h-70,center+94),w-30,20);}
    _gallery.frame=self.bounds;
    _done.frame=CGRectMake(w-90,8,80,30);CGFloat optW=(w-30)/2;
    NSArray *opts=[NSArray arrayWithObjects:_secondsButton,_motionButton,_musicButton,_accentButton,nil];
    for(NSUInteger i=0;i<4;i++)[[opts objectAtIndex:i] setFrame:CGRectMake(10+(i%2)*(optW+10),44+(i/2)*34,optW,29)];
    _fontButton.frame=CGRectMake(10,112,optW,29);_fontPreview.frame=CGRectMake(20+optW,112,optW,29);
    _table.frame=CGRectMake(0,150,w,MAX(0,h-150));
}
- (void)dealloc{
    [_spark.layer removeAllAnimations];_table.delegate=nil;_table.dataSource=nil;
    [_fontChoice release];[_fontOptions release];[_meters release];[_meterTracks release];[_meterFills release];[_meterNames release];
    [_shortTime release];[_longTime release];[_period release];[_dateFormat release];[_lastTime release];[super dealloc];
}
@end
