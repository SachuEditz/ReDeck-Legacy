#import "DeckStats.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"
#define SLATEBG RD_BG
#define SLATECARD RD_PANEL
static UIFont *PCStatsFont(CGFloat n,BOOL bold){UIFont *f=[UIFont fontWithName:bold?@"AvenirNext-DemiBold":@"AvenirNext-Medium" size:n];return f?:[UIFont systemFontOfSize:n];}
static NSNumber *PCStatsNumber(id n){return [n isKindOfClass:[NSNumber class]]?n:nil;}
static NSString *PCStatsValue(id n,NSString *suffix){NSNumber *v=PCStatsNumber(n);return v?[NSString stringWithFormat:@"%.0f%@",[v doubleValue],suffix]:@"—";}
static NSString *PCStatsMemory(id used,id total){if(!PCStatsNumber(used)||!PCStatsNumber(total))return @"Unavailable";return [NSString stringWithFormat:@"%.1f / %.1f GB",[used doubleValue],[total doubleValue]];}
@interface PCStatsCard : UIView { UILabel *_name,*_value,*_detail; UIView *_track,*_fill; CGFloat _fraction; }
- (id)initWithName:(NSString *)name color:(UIColor *)color;
- (void)setCardName:(NSString *)name;
- (void)value:(NSString *)value detail:(NSString *)detail load:(NSNumber *)load;
@end
@implementation PCStatsCard
- (UILabel *)make:(CGFloat)size bold:(BOOL)bold color:(UIColor *)color {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];l.backgroundColor=[UIColor clearColor];l.textColor=color;l.font=PCStatsFont(size,bold);l.adjustsFontSizeToFitWidth=YES;[self addSubview:l];return l;
}
- (id)initWithName:(NSString *)name color:(UIColor *)color {
    if((self=[super initWithFrame:CGRectZero])){
        self.backgroundColor=SLATECARD;RDCard(self,9);
        _name=[self make:12 bold:YES color:color];_name.text=name;
        _value=[self make:25 bold:YES color:[UIColor whiteColor]];
        _detail=[self make:11 bold:NO color:[UIColor lightGrayColor]];
        _track=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _track.backgroundColor=[UIColor colorWithWhite:1 alpha:.12];_track.layer.cornerRadius=2;_track.clipsToBounds=YES;[self addSubview:_track];
        _fill=[[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        _fill.backgroundColor=color;_fill.layer.cornerRadius=2;[_track addSubview:_fill];
    }return self;
}
- (void)setCardName:(NSString *)name{_name.text=name;}
- (void)value:(NSString *)value detail:(NSString *)detail load:(NSNumber *)load{
    _value.text=value;_detail.text=detail;_track.hidden=!load;
    _fraction=load?MIN(1,MAX(0,[load floatValue]/100)):0;
    [self setNeedsLayout];
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    _name.frame=CGRectMake(9,5,w-18,15);_value.frame=CGRectMake(9,20,w-18,MAX(18,h-49));
    _detail.frame=CGRectMake(9,h-18,w-18,14);_track.frame=CGRectMake(9,h-25,w-18,4);
    _fill.frame=CGRectMake(0,0,MAX(0,w-18)*_fraction,4);
}
@end
@implementation DeckStats
- (id)initWithFrame:(CGRect)frame{
    if((self=[super initWithFrame:frame])){
        self.backgroundColor=SLATEBG;
        _gpuName=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];_gpuName.backgroundColor=[UIColor clearColor];_gpuName.font=PCStatsFont(12,NO);
        _gpuName.textColor=[UIColor lightGrayColor];_gpuName.textAlignment=NSTextAlignmentCenter;_gpuName.adjustsFontSizeToFitWidth=YES;[self addSubview:_gpuName];
        _mode=[[[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:@"Auto",@"AMD",@"RTX",@"Both",nil]] autorelease];
        _mode.segmentedControlStyle=UISegmentedControlStyleBar;_mode.tintColor=RD_BORDER;
        _mode.selectedSegmentIndex=0;[_mode addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];[self addSubview:_mode];
        NSArray *names=[NSArray arrayWithObjects:@"CPU load",@"Memory",@"GPU load",@"VRAM",@"GPU temp",@"CPU temp",nil];
        NSArray *colors=[NSArray arrayWithObjects:RD_ACCENT,RD_INK,[UIColor colorWithRed:.55 green:.89 blue:.60 alpha:1],RD_MUTED,[UIColor colorWithRed:1 green:.66 blue:.42 alpha:1],[UIColor colorWithRed:.95 green:.65 blue:.72 alpha:1],nil];
        NSMutableArray *arr=[NSMutableArray array];for(NSUInteger i=0;i<[names count];i++){
            PCStatsCard *card=[[[PCStatsCard alloc] initWithName:[names objectAtIndex:i] color:[colors objectAtIndex:i]] autorelease];[self addSubview:card];[arr addObject:card];
        }_cards=[arr copy];[self updateMetrics:nil];
    }return self;
}
- (NSString *)selectedMode{
    switch(_mode.selectedSegmentIndex){case 1:return @"amd";case 2:return @"nvidia";case 3:return @"both";default:return @"auto";}
}
- (void)modeChanged{[self updateMetrics:nil];}
- (void)card:(NSUInteger)i name:(NSString *)name value:(NSString *)value detail:(NSString *)detail load:(NSNumber *)load{
    PCStatsCard *card=[_cards objectAtIndex:i];[card setCardName:name];[card value:value detail:detail load:load];
}
- (void)gpuCards:(NSDictionary *)g index:(NSUInteger)i prefix:(NSString *)prefix{
    if(![g isKindOfClass:[NSDictionary class]])g=nil;
    BOOL shared=[[g objectForKey:@"memory_kind"] isEqual:@"shared"];
    NSNumber *load=PCStatsNumber([g objectForKey:@"load"]);
    NSNumber *used=PCStatsNumber([g objectForKey:shared?@"shared_used_gib":@"vram_used_gib"]);
    NSNumber *total=PCStatsNumber([g objectForKey:shared?@"shared_total_gib":@"vram_total_gib"]);
    NSNumber *pct=used && [total doubleValue]>0?[NSNumber numberWithDouble:100*[used doubleValue]/[total doubleValue]]:nil;
    NSString *mem=shared?@"Shared RAM":@"VRAM";
    [self card:i name:[prefix stringByAppendingString:@"GPU load"] value:PCStatsValue(load,@"%") detail:load?@"GPU utilization":(g?@"No counter sample":@"Not detected") load:load];
    [self card:i+1 name:[prefix stringByAppendingString:mem] value:PCStatsValue(pct,@"%") detail:PCStatsMemory(used,total) load:pct];
}
- (void)updateMetrics:(NSDictionary *)m{
    NSDictionary *cpu=[m objectForKey:@"cpu"],*ram=[m objectForKey:@"ram"],*gpu=[m objectForKey:@"gpu"];
    if(![cpu isKindOfClass:[NSDictionary class]])cpu=nil;if(![ram isKindOfClass:[NSDictionary class]])ram=nil;if(![gpu isKindOfClass:[NSDictionary class]])gpu=nil;
    NSNumber *cl=PCStatsNumber([cpu objectForKey:@"load"]),*rl=PCStatsNumber([ram objectForKey:@"load"]);
    [self card:0 name:@"CPU load" value:PCStatsValue(cl,@"%") detail:cl?@"Total CPU":@"Waiting for sample" load:cl];
    [self card:1 name:@"Memory" value:PCStatsValue(rl,@"%") detail:PCStatsMemory([ram objectForKey:@"used_gib"],[ram objectForKey:@"total_gib"]) load:rl];
    if([[self selectedMode] isEqualToString:@"both"]){
        NSDictionary *amd=nil,*nv=nil; id rows=[m objectForKey:@"gpus"];
        if([rows isKindOfClass:[NSArray class]])for(id row in rows){
            if(![row isKindOfClass:[NSDictionary class]])continue;
            if([[row objectForKey:@"vendor"] isEqual:@"amd"] && !amd)amd=row;
            if([[row objectForKey:@"vendor"] isEqual:@"nvidia"] && !nv)nv=row;
        }
        [self gpuCards:amd index:2 prefix:@"AMD "];[self gpuCards:nv index:4 prefix:@"RTX "];
        _gpuName.text=m?@"AMD + NVIDIA · Windows counters":@"Waiting for PC";
    }else{
        [self gpuCards:gpu index:2 prefix:@""];
        NSNumber *gt=PCStatsNumber([gpu objectForKey:@"temp_c"]),*ct=PCStatsNumber([cpu objectForKey:@"temp_c"]);
        [self card:4 name:@"GPU temp" value:PCStatsValue(gt,@"°C") detail:gt?@"GPU sensor":@"Sensor unavailable" load:nil];
        [self card:5 name:@"CPU temp" value:PCStatsValue(ct,@"°C") detail:ct?@"CPU sensor":@"Sensor unavailable" load:nil];
        id name=[gpu objectForKey:@"name"];
        _gpuName.text=[name isKindOfClass:[NSString class]]?name:(m?@"GPU unavailable":@"Waiting for PC");
    }
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<20 || h<20)return;
    _mode.frame=CGRectMake(10,0,w-20,28);
    _gpuName.frame=CGRectMake(10,30,w-20,18);
    NSInteger cols=w>380?3:2,rows=w>380?2:3;
    CGFloat gap=8,margin=10,top=51,tw=(w-2*margin-(cols-1)*gap)/cols,th=(h-top-10-(rows-1)*gap)/rows;
    for(NSUInteger i=0;i<[_cards count];i++)[[_cards objectAtIndex:i] setFrame:CGRectMake(margin+(i%cols)*(tw+gap),top+(i/cols)*(th+gap),tw,MAX(40,th))];
}
- (void)dealloc{[_cards release];[super dealloc];}
@end
