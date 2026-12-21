#import "ReDeckAuth.h"
#import "DeckApps.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"
#define PCAPPBG RD_BG
#define PCAPPPANEL RD_PANEL
static NSString *PCAppStr(id x){return [x isKindOfClass:[NSString class]]?x:@"";}
static NSString *PCAppEscape(NSString *s){
    NSMutableString *r=[NSMutableString string];const unsigned char *p=(const unsigned char *)[s UTF8String];
    for(;p && *p;p++)[r appendFormat:@"%%%02X",(unsigned int)*p];return r;
}
static NSData *PCAppDecode(NSString *s) {
    if (![s length] || [s length]>2700000) return nil;
    NSMutableData *out=[NSMutableData dataWithCapacity:[s length]*3/4];
    unsigned int acc=0; int bits=0;
    const unsigned char *p=(const unsigned char *)[s UTF8String];
    for (;p && *p;p++) {
        int c=*p,v=-1;
        if(c>='A'&&c<='Z')v=c-'A'; else if(c>='a'&&c<='z')v=c-'a'+26;
        else if(c>='0'&&c<='9')v=c-'0'+52; else if(c=='+')v=62; else if(c=='/')v=63;
        else if(c=='=')break; else return nil;
        acc=(acc<<6)|(unsigned int)v; bits+=6;
        if(bits>=8){bits-=8; unsigned char b=(acc>>bits)&255; [out appendBytes:&b length:1];}
    }
    return out;
}
@interface DeckApps ()
- (void)request:(NSString *)path post:(BOOL)post;
- (void)rebuild;
@end
@implementation DeckApps
- (UIButton *)button:(NSString *)title action:(SEL)action parent:(UIView *)parent {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom]; RDCard(b,9);b.backgroundColor=PCAPPPANEL;
    b.titleLabel.font=RDFont(13,YES);b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b setTitle:title forState:UIControlStateNormal];[b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];[parent addSubview:b];return b;
}
- (UILabel *)label:(CGFloat)size {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease]; l.backgroundColor=[UIColor clearColor];
    l.textColor=[UIColor whiteColor];l.textAlignment=NSTextAlignmentCenter;l.font=RDFont(size,NO);l.adjustsFontSizeToFitWidth=YES;
    [self addSubview:l];return l;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action {
    if((self=[super initWithFrame:frame])){
        _target=target;_action=action;self.backgroundColor=PCAPPBG;
        _back=[self button:@"Back" action:@selector(back) parent:self];_refresh=[self button:@"Refresh" action:@selector(refresh) parent:self];
        _title=[self label:20];_title.text=@"My apps";_status=[self label:12];_status.numberOfLines=2;
        _grid=[[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];[self addSubview:_grid];
        _buttons=[[NSMutableArray alloc] init];
        _tabs=[[[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:@"Apps",@"Open",@"Background",nil]] autorelease];
        _tabs.segmentedControlStyle=UISegmentedControlStyleBar; _tabs.tintColor=RD_BORDER; _tabs.selectedSegmentIndex=0;
        [_tabs addTarget:self action:@selector(tabChanged:) forControlEvents:UIControlEventValueChanged];[self addSubview:_tabs];
        _table=[[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];
        _table.backgroundColor=PCAPPBG;_table.separatorColor=PCAPPPANEL;_table.rowHeight=44;_table.dataSource=self;_table.delegate=self;
        _table.hidden=YES;[self addSubview:_table];
    }return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<10 || h<10)return;
    _back.frame=CGRectMake(8,4,66,32);_refresh.frame=CGRectMake(w-78,4,70,32);_title.frame=CGRectMake(78,4,w-156,32);
    _tabs.frame=CGRectMake(8,40,w-16,32);
    _status.frame=CGRectMake(8,75,w-16,29);_grid.frame=CGRectMake(0,108,w,MAX(1,h-108));
    _table.frame=CGRectMake(8,108,w-16,MAX(1,h-108));
    NSInteger cols=w>h?5:3; CGFloat gap=8,margin=10,tw=(w-2*margin-(cols-1)*gap)/cols,th=82;
    NSUInteger i=0;
    for(UIButton *b in _buttons){b.frame=CGRectMake(margin+(i%cols)*(tw+gap),4+(i/cols)*(th+gap),tw,th);
        for(UIView *v in b.subviews){
            if(v.tag==101)v.frame=CGRectMake(3,52,tw-6,26);
            if(v.tag==102)v.frame=CGRectMake((tw-38)/2,8,38,38);
        }i++;}
    _grid.contentSize=CGSizeMake(w,MAX(_grid.bounds.size.height,8+((i+cols-1)/cols)*(th+gap)));
}
- (BOOL)active{return !self.hidden && self.window && [UIApplication sharedApplication].applicationState==UIApplicationStateActive;}
- (void)open {self.hidden=NO;_generation++;_busy=NO;_tab=0;_tabs.selectedSegmentIndex=0;_grid.hidden=NO;_table.hidden=YES;[self refresh];}
- (void)close {
    self.hidden=YES;_generation++;_busy=NO;
    if(_alert){_alert.delegate=nil;[_alert dismissWithClickedButtonIndex:0 animated:NO];[_alert release];_alert=nil;}
    [_windowID release];_windowID=nil;
}
- (void)back {[_target performSelector:_action];}
- (void)refresh {if(!_busy)[self request:_tab==0?@"/api/apps":@"/api/tasks" post:NO];}
- (void)tabChanged:(UISegmentedControl *)sender {
    if(_busy){sender.selectedSegmentIndex=_tab;return;}
    _tab=sender.selectedSegmentIndex;_grid.hidden=_tab!=0;_table.hidden=_tab==0;
    [_taskRows release];_taskRows=nil;[_table reloadData];[self refresh];
}
- (void)rebuild {
    for(UIButton *b in _buttons)[b removeFromSuperview];[_buttons removeAllObjects];
    NSUInteger i=0;
    for(NSDictionary *r in _apps){
        if(![r isKindOfClass:[NSDictionary class]])continue;
        UIButton *b=[self button:@"" action:@selector(launch:) parent:_grid];b.tag=i++;
        UILabel *name=[[[UILabel alloc] initWithFrame:CGRectMake(3,52,1,26)] autorelease];name.text=PCAppStr([r objectForKey:@"name"]);name.textColor=[UIColor whiteColor];name.backgroundColor=[UIColor clearColor];name.textAlignment=NSTextAlignmentCenter;name.font=RDFont(11,NO);name.adjustsFontSizeToFitWidth=YES;name.numberOfLines=2;
        name.frame=CGRectMake(3,52,MAX(1,b.bounds.size.width-6),26);name.tag=101; name.autoresizingMask=UIViewAutoresizingNone;[b addSubview:name];
        NSData *bytes=PCAppDecode(PCAppStr([r objectForKey:@"icon"]));UIImage *icon=bytes?[UIImage imageWithData:bytes]:nil;
        UIImageView *image=[[[UIImageView alloc] initWithImage:icon] autorelease];image.frame=CGRectMake((b.bounds.size.width-38)/2,8,38,38);image.tag=102;image.autoresizingMask=UIViewAutoresizingNone;image.contentMode=UIViewContentModeScaleAspectFit;[b addSubview:image];
        if(!icon){UILabel *fallback=[[[UILabel alloc] initWithFrame:image.frame] autorelease];fallback.text=@"▣";fallback.textAlignment=NSTextAlignmentCenter;fallback.font=RDFont(28,YES);fallback.textColor=[UIColor lightGrayColor];fallback.backgroundColor=[UIColor clearColor];fallback.tag=102;fallback.autoresizingMask=UIViewAutoresizingNone;[b addSubview:fallback];}
        [_buttons addObject:b];
    }[self setNeedsLayout];
}
- (void)launch:(UIButton *)b {
    if(!_busy && b.tag>=0 && (NSUInteger)b.tag<[_apps count]){
        NSDictionary *r=[_apps objectAtIndex:b.tag];
        [self request:[NSString stringWithFormat:@"/api/apps?action=launch&id=%@",PCAppEscape(PCAppStr([r objectForKey:@"id"]))] post:YES];
    }
}
- (void)request:(NSString *)path post:(BOOL)post {
    if(_busy || ![self active])return;_busy=YES;NSUInteger generation=_generation;
    _status.text=post?@"Sending request…":@"Loading…";_refresh.enabled=NO;_tabs.enabled=NO;_table.allowsSelection=NO;
    for(UIButton *b in _buttons)b.enabled=NO;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    RDApplyAuth(r);[r setHTTPMethod:post?@"POST":@"GET"];if(post)[r setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
        if(generation!=_generation)return;_busy=NO;_refresh.enabled=YES;_tabs.enabled=YES;_table.allowsSelection=_tab==1;
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=(!error && data && [data length]<3000000)?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        if(code!=200 || ![d isKindOfClass:[NSDictionary class]]){_status.text=@"Request failed — refresh";return;}
        if(post){
            BOOL ok=[[d objectForKey:@"ok"] boolValue];
            if([d objectForKey:@"focused"])_status.text=[[d objectForKey:@"focused"] boolValue]?@"Window focused":@"Opened / requested — Windows may keep it behind";
            else _status.text=ok?(_tab==0?@"Launch requested":@"Close requested — check Windows for save prompts"):@"Request failed";
            for(UIButton *b in _buttons)b.enabled=YES;return;
        }
        if(_tab!=0){
            NSArray *rows=[d objectForKey:_tab==1?@"windows":@"background"];
            if(![rows isKindOfClass:[NSArray class]] || [rows count]>100){_status.text=@"Invalid task list";return;}
            [_taskRows release];_taskRows=[rows copy];[_table reloadData];
            _status.text=_tab==1?@"Tap a window to switch or close":@"Background processes — read only";
            return;
        }
        NSArray *rows=[d objectForKey:@"apps"]; if(![rows isKindOfClass:[NSArray class]] || [rows count]>60){_status.text=@"Invalid app list";return;}
        NSMutableArray *valid=[NSMutableArray array];for(id v in rows)if([v isKindOfClass:[NSDictionary class]] && [PCAppStr([v objectForKey:@"id"]) length])[valid addObject:v];
        [_apps release];_apps=[valid copy];[self rebuild];
        _status.text=[_apps count]?@"Tap an app to open on Windows":@"Add shortcuts on Windows, then tap Refresh";
    }];
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {return [_taskRows count];}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)index {
    static NSString *ident=@"PCDeckTask";
    UITableViewCell *c=[table dequeueReusableCellWithIdentifier:ident];
    if(!c)c=[[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:ident] autorelease];
    c.backgroundColor=PCAPPPANEL;c.textLabel.textColor=[UIColor whiteColor];c.textLabel.font=RDFont(13,YES);
    c.detailTextLabel.textColor=[UIColor lightGrayColor];c.detailTextLabel.font=RDFont(11,NO);
    NSDictionary *r=[_taskRows objectAtIndex:index.row];
    c.textLabel.text=PCAppStr([r objectForKey:_tab==1?@"title":@"name"]);
    c.detailTextLabel.text=_tab==1?[NSString stringWithFormat:@"%@  •  %.0f MB%@",PCAppStr([r objectForKey:@"name"]),[[r objectForKey:@"memory_mb"] doubleValue],[[r objectForKey:@"minimized"] boolValue]?@"  •  Minimized":@""]:[NSString stringWithFormat:@"%@ processes  •  %.0f MB",[r objectForKey:@"count"],[[r objectForKey:@"memory_mb"] doubleValue]];
    c.accessoryType=_tab==1?UITableViewCellAccessoryDisclosureIndicator:UITableViewCellAccessoryNone;
    return c;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)index {
    [table deselectRowAtIndexPath:index animated:YES];
    if(_tab!=1 || _busy || _alert || index.row>=(NSInteger)[_taskRows count])return;
    NSDictionary *r=[_taskRows objectAtIndex:index.row];
    [_windowID release];_windowID=[PCAppStr([r objectForKey:@"id"]) copy];
    _alert=[[UIAlertView alloc] initWithTitle:PCAppStr([r objectForKey:@"title"]) message:@"Closing may show a save prompt on your PC." delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Switch to window",@"Close window",nil];
    [_alert show];
}
- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if(alert!=_alert)return;
    NSString *key=[[_windowID retain] autorelease];[_windowID release];_windowID=nil;
    [_alert release];_alert=nil;
    if(![self active] || index==0 || ![key length])return;
    if(index==1)[self request:[NSString stringWithFormat:@"/api/tasks?action=focus&id=%@",PCAppEscape(key)] post:YES];
    else if(index==2)[self request:[NSString stringWithFormat:@"/api/tasks?action=close&id=%@&confirm=1",PCAppEscape(key)] post:YES];
}
- (void)dealloc {[_apps release];[_buttons release];[_taskRows release];[_windowID release];_alert.delegate=nil;[_alert release];[super dealloc];}
@end
