#ifndef REDECK_THEME_H
#define REDECK_THEME_H
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#define RD_BG [UIColor colorWithRed:16.0/255.0 green:16.0/255.0 blue:19.0/255.0 alpha:1]
#define RD_PANEL [UIColor colorWithRed:29.0/255.0 green:29.0/255.0 blue:34.0/255.0 alpha:1]
#define RD_BORDER [UIColor colorWithRed:52.0/255.0 green:50.0/255.0 blue:56.0/255.0 alpha:1]
#define RD_RED [UIColor colorWithRed:241.0/255.0 green:60.0/255.0 blue:70.0/255.0 alpha:1]
#define RD_ACCENT [UIColor colorWithRed:255.0/255.0 green:105.0/255.0 blue:115.0/255.0 alpha:1]
#define RD_MUTED [UIColor colorWithRed:178.0/255.0 green:177.0/255.0 blue:185.0/255.0 alpha:1]
#define RD_GREEN [UIColor colorWithRed:0.40 green:0.85 blue:0.61 alpha:1]
#define RD_AMBER [UIColor colorWithRed:1 green:0.75 blue:0.38 alpha:1]
#define RD_INK [UIColor colorWithWhite:0.96 alpha:1]
static inline UIFont *RDFont(CGFloat size, BOOL bold) {
    UIFont *font=[UIFont fontWithName:bold?@"AvenirNext-DemiBold":@"AvenirNext-Medium" size:size];
    return font?: (bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size]);
}
static inline void RDCard(UIView *v, CGFloat radius) {
    v.layer.cornerRadius=radius;
    v.layer.borderWidth=0.5;
    v.layer.borderColor=RD_BORDER.CGColor;
}
#endif
