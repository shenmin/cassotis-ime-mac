#import "CustomPhraseEditor.h"
#import "CandidateAppearance.h"
#import "ProductName.h"
#include <cmath>
#include <iterator>

NSString *CassotisDisplayVersion(void) {
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    // Unbundled native fixtures read the same checked-in resource as the app.
    if(!version.length) version=[NSDictionary dictionaryWithContentsOfFile:@"resources/Info.plist"][@"CFBundleShortVersionString"];
    return version?:@"";
}

NSArray<NSString *> *CassotisCandidateThemeNames(void) {
    return @[@"跟随系统", @"晴白", @"深色", @"月白", @"青瓷", @"晴蓝", @"松墨", @"靛夜",
             @"新茗", @"花信", @"月岭", @"晴帆", @"鎏金"];
}
NSArray<NSNumber *> *CassotisCandidateFontSizes(void) { return @[@12,@14,@16,@18,@20,@22,@24,@28,@32]; }
CGFloat CassotisCandidateFontSize(NSUserDefaults *defaults) {
    CGFloat size=[defaults doubleForKey:@"CandidateFontSize"];
    return std::isfinite(size) && size>0 ? MIN(32,MAX(12,size)) : 14;
}
NSInteger CassotisCandidateTheme(NSUserDefaults *defaults) {
    NSInteger theme=[defaults integerForKey:@"CandidateTheme"];
    return theme>=0 && theme<(NSInteger)CassotisCandidateThemeNames().count ? theme : 0;
}
static NSColor *rgb(uint32_t value) {
    return [NSColor colorWithSRGBRed:((value>>16)&255)/255.0 green:((value>>8)&255)/255.0
        blue:(value&255)/255.0 alpha:1];
}
static NSColor *blend(NSColor *background, NSColor *foreground, CGFloat fraction) {
    auto channel=[&](CGFloat back,CGFloat front) {
        return round(255*(back*(1-fraction)+front*fraction))/255;
    };
    return [NSColor colorWithSRGBRed:channel(background.redComponent,foreground.redComponent)
        green:channel(background.greenComponent,foreground.greenComponent)
        blue:channel(background.blueComponent,foreground.blueComponent) alpha:1];
}
CassotisCandidateColors CassotisColors(NSInteger theme, NSAppearance *appearance) {
    // Exact RGB values from Windows 2.13.0 src/ui/nc_candidate_theme.pas.
    static const uint32_t palettes[][13]={
        {0xfcfdff,0xd6dfec,0x181818,0x627080,0x707a86,0x2e7d32,0x1d65c1,0xe8f0fe,0xadc6eb,0x141414,0x1b5e20,0x174f9a,0x4c5662},
        {0xf8f5ee,0xe0d8ca,0x242b30,0x706a60,0x787268,0x478053,0x2768a8,0xeae1d2,0xccbea9,0x1e2226,0x2f6c3c,0x1d568f,0x5f584e},
        {0xebf4ef,0xbed6cc,0x1e3a32,0x577069,0x586f69,0x236c46,0x176f9f,0xd3e7de,0x97beb0,0x163029,0x195b39,0x105b84,0x435d57},
        {0xe7f3f9,0xb8d3e1,0x1b3648,0x567487,0x5a7688,0x237074,0x1469a8,0xd5e8f1,0x8bb8cf,0x142d3e,0x185e62,0x0e5489,0x415e70},
        {0x192120,0x475852,0xe5ebe4,0xa0aea6,0x93a199,0x85d898,0x70bdeb,0x364b45,0x5e8074,0xf4f8f2,0xb3eabf,0x9cd6f4,0xbbc8c1},
        {0x1a2238,0x435074,0xe8edf8,0xa6b0cc,0x97a3c2,0x89d4be,0x79bfff,0x304167,0x5a71aa,0xf6f9ff,0xb0ebda,0xabd8ff,0xbec9e5},
        {0x252628,0x4c4e52,0xf0f0f2,0xb5b7bc,0xa9adb5,0x96d69b,0x92c6fc,0x414a5b,0x65799c,0xffffff,0xb3eabf,0xabd8ff,0xd1d9e8},
        {0xf5fbf5,0xb6d3ba,0x17372b,0x386b4d,0x5a7268,0x496716,0x00705e,0xd3eed3,0x4b9865,0x17372b,0x3f5d1a,0x056554,0x466555},
        {0xfdf6e9,0xe1c6b0,0x402722,0x8e4d36,0x79655e,0x4e692f,0xa93a2e,0xfadbca,0xca6950,0x402722,0x4b5c2c,0x94362c,0x6e544c},
        {0x141f36,0x465e84,0xeff6ff,0xa4c5e8,0xadb6c3,0xb1e4a6,0x67dce6,0x2d476f,0x86bdf2,0xeff6ff,0xbde8b8,0x82e1eb,0xbecadb},
        {0xe8f3fe,0xa0c4e6,0x133058,0x3362a1,0x536a8a,0x0f6e5d,0x0a5bb6,0xc7e0fc,0x4a86d1,0x133058,0x10625c,0x0c52a3,0x405c81},
        {0x191917,0x6d5939,0xfaf4e1,0xd8c091,0xb6b2a4,0xa6dbba,0xfbc86c,0x4a3a25,0xdbb063,0xfaf4e1,0xb7e0c2,0xfbd183,0xcec6b2}
    };
    NSInteger index=0;
    if(theme==0) {
        NSString *match=[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]];
        index=[match isEqual:NSAppearanceNameDarkAqua]?6:0;
    } else if(theme==2) index=6;
    else if(theme>=3 && theme<=7) index=theme-2;
    else if(theme>=8 && theme<=12) index=theme-1;
    const uint32_t *p=palettes[index];
    return {rgb(p[0]),rgb(p[1]),rgb(p[2]),rgb(p[3]),rgb(p[4]),rgb(p[5]),rgb(p[6]),
        rgb(p[7]),rgb(p[8]),rgb(p[9]),rgb(p[10]),rgb(p[11]),rgb(p[12]),(index>=4 && index<=6) || index==9 || index==11};
}

@interface CassotisCandidateButton : NSButton
@property(nonatomic, strong) NSColor *fillColor;
@property(nonatomic, strong) NSColor *strokeColor;
@property(nonatomic) CGFloat trailingInset;
// Zero keeps normal padding. A positive value uses the compact row layout.
@property(nonatomic) CGFloat rowTextScale;
- (CGFloat)compactMargins;
@end
@implementation CassotisCandidateButton
- (CGFloat)compactMargins { return self.trailingInset>0?12+self.trailingInset:8; }
- (NSSize)intrinsicContentSize {
    NSSize text=self.attributedTitle.size;
    return NSMakeSize(ceil(text.width)+16+self.trailingInset,ceil(text.height)+8);
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if(self.fillColor) {
        NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,0.5,0.5) xRadius:5 yRadius:5];
        [self.fillColor setFill]; [path fill];
        [self.strokeColor setStroke]; path.lineWidth=1; [path stroke];
    }
    CGFloat scale=self.rowTextScale>0?self.rowTextScale:1;
    CGFloat inset=self.rowTextScale>0?4:8;
    CGFloat margins=self.rowTextScale>0?self.compactMargins:16+self.trailingInset;
    CGFloat width=MAX(0,NSWidth(self.bounds)-margins);
    CGFloat height=self.attributedTitle.size.height;
    NSRect text=NSMakeRect(inset,floor((NSHeight(self.bounds)-height)/2),width,height);
    if(scale<1) {
        [NSGraphicsContext saveGraphicsState];
        NSAffineTransform *transform=[NSAffineTransform transform];
        [transform translateXBy:inset yBy:floor((NSHeight(self.bounds)-height*scale)/2)];
        [transform scaleBy:scale]; [transform concat];
        text=NSMakeRect(0,0,width/scale,height);
    }
    [self.attributedTitle drawWithRect:text options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingTruncatesLastVisibleLine];
    if(scale<1) [NSGraphicsContext restoreGraphicsState];
}
@end

@interface CassotisCandidateRemoveButton : NSButton
@end
@implementation CassotisCandidateRemoveButton
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    // Keep the small mark close to the word; the rest of the control remains
    // an easy click target on its right, outside the candidate text.
    NSRect box=NSMakeRect(MIN(4,MAX(0,self.bounds.size.width-10)),floor((self.bounds.size.height-10)/2),10,10);
    NSBezierPath *outline=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(box,0.5,0.5) xRadius:2 yRadius:2];
    [rgb(self.highlighted?0xffcdd2:0xffedef) setFill]; [outline fill];
    [rgb(0xe57373) setStroke]; [outline stroke];
    NSBezierPath *cross=[NSBezierPath bezierPath]; cross.lineWidth=1.1;
    [cross moveToPoint:NSMakePoint(NSMinX(box)+3,NSMinY(box)+3)];
    [cross lineToPoint:NSMakePoint(NSMaxX(box)-3,NSMaxY(box)-3)];
    [cross moveToPoint:NSMakePoint(NSMinX(box)+3,NSMaxY(box)-3)];
    [cross lineToPoint:NSMakePoint(NSMaxX(box)-3,NSMinY(box)+3)];
    [rgb(0xb71c1c) setStroke]; [cross stroke];
}
@end

// Position each motif by its horizontal anchor in the original image.
// The fan anchor falls between the two smaller fans.
struct ArtworkSpec {
    NSString *name;
    CGFloat anchorX, heightScale;
};
static const ArtworkSpec artworkSpecs[]={
    {@"tea-sprig",      0.775, 1},
    {@"peach-blossom",  0.805, 1},
    {@"moon-ridge",     0.816, 1},
    {@"blue-sail",      0.816, 0.75},
    {@"gilt-fans",      0.830, 1}
};

static NSImage *themeIllustration(NSInteger index) {
    if(index<0 || index>=std::ssize(artworkSpecs)) return nil;
    static NSArray<NSImage *> *images;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableArray *loaded=[NSMutableArray array];
        for(const auto &spec:artworkSpecs) {
            NSString *name=spec.name;
            NSString *path=[NSBundle.mainBundle pathForResource:name ofType:@"png" inDirectory:@"skins"];
            if(!path && ![NSBundle.mainBundle.bundlePath.pathExtension isEqual:@"app"])
                path=[NSString stringWithFormat:@"resources/skins/%@.png",name];
            [loaded addObject:(path?[[NSImage alloc] initWithContentsOfFile:path]:nil)?:NSNull.null];
        }
        images=[loaded copy];
    });
    id image=images[index];
    return [image isKindOfClass:NSImage.class]?image:nil;
}

// Windows decorates unused preedit space. IMK shows preedit in the client,
// so use only the already available space between the completion and logo.
static constexpr CGFloat artworkGap=8, artworkOverlap=14;
@interface CassotisCandidateArtwork : NSView
@property(nonatomic, strong) NSImage *image;
@property(nonatomic, strong) NSColor *paper;
@property(nonatomic) CGFloat heightScale;
@property(nonatomic) CGFloat anchorX;
- (void)placeAfter:(CGFloat)left logoX:(CGFloat)logoX height:(CGFloat)height;
@end
@implementation CassotisCandidateArtwork
- (NSView *)hitTest:(NSPoint)point { (void)point; return nil; }
- (void)placeAfter:(CGFloat)left logoX:(CGFloat)logoX height:(CGFloat)height {
    // Only the soft edge of the illustration may run under the logo. Keep its
    // visibility threshold independent of this overlap, even on narrow pages.
    CGFloat room=MAX(0,logoX-artworkGap-left);
    self.hidden=room<MAX(52,MIN(72,2*height));
    self.frame=NSMakeRect(left,-6,MAX(0,logoX+artworkOverlap-left),height);
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    NSRect bounds=self.bounds;
    CGFloat width=NSWidth(bounds), height=NSHeight(bounds);
    // The subject of each panorama is at the right. Crop the left as text
    // grows, keeping the artwork at a constant scale for this footer.
    CGFloat aspect=self.image.size.width/self.image.size.height;
    CGFloat span=NSMaxX(self.frame)-artworkOverlap-artworkGap;
    CGFloat imageWidth=MIN(MIN(height,32)*self.heightScale*aspect,span*2.5);
    CGFloat imageHeight=imageWidth/aspect;
    CGFloat x=width-artworkOverlap-23-self.anchorX*imageWidth;
    NSRect target=NSMakeRect(x,(height-imageHeight)/2,imageWidth,imageHeight);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(bounds);
    [self.image drawInRect:target fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
        fraction:0.82 respectFlipped:NO hints:@{NSImageHintInterpolation:@(NSImageInterpolationHigh)}];
    // The bundled illustrations have opaque backgrounds. Blend both ends
    // into the theme so that cropping never leaves a hard vertical edge.
    NSGradient *fade=[[NSGradient alloc] initWithStartingColor:self.paper
        endingColor:[self.paper colorWithAlphaComponent:0]];
    CGFloat fadeSpan=NSWidth(self.superview.bounds)-NSMinX(self.frame);
    CGFloat leading=MIN(fadeSpan*0.3,height*1.5);
    // A short branch can end before the right edge of the view.
    CGFloat fadeStart=width-2*artworkOverlap, fadeEnd=MIN(width,NSMaxX(target));
    [fade drawInRect:NSMakeRect(0,0,leading,height) angle:0];
    [fade drawInRect:NSMakeRect(fadeStart,0,fadeEnd-fadeStart,height) angle:180];
    [NSGraphicsContext restoreGraphicsState];
}
@end

@interface CassotisCandidateContent : NSView
@property(nonatomic) NSSize preferredSize;
@property(nonatomic) CGFloat rowHeight;
@property(nonatomic) BOOL vertical;
@property(nonatomic, strong) NSArray<NSArray<NSView *> *> *rows;
@property(nonatomic, strong) NSView *activeRow;
@property(nonatomic, strong) NSView *activeRowIndicator;
@property(nonatomic) NSInteger activeRowIndex;
@property(nonatomic, strong) NSView *footer;
@property(nonatomic, strong) NSView *separator;
@property(nonatomic, strong) NSButton *completion;
@property(nonatomic, strong) NSImageView *logo;
@property(nonatomic, strong) CassotisCandidateArtwork *illustration;
@property(nonatomic, strong) NSTextField *version;
@property(nonatomic, strong) NSTextField *debugLabel;
@property(nonatomic, strong) NSTextField *debugText;
@end
@implementation CassotisCandidateContent
- (NSSize)intrinsicContentSize { return self.preferredSize; }
- (NSSize)fittingSize { return self.preferredSize; }
- (void)layout {
    [super layout];
    constexpr CGFloat padding=8,gap=4;
    CGFloat inner=MAX(0,self.bounds.size.width-2*padding);
    for(NSUInteger row=0;row<self.rows.count;++row) {
        NSArray<NSView *> *items=self.rows[row];
        CGFloat available=MAX(0,inner-gap*MAX(0,(NSInteger)items.count-1));
        // Long text truncates within its row; all nine keyboard choices remain visible.
        std::vector<CGFloat> widths;
        CGFloat naturalWidth=0;
        for(NSView *item in items) {
            CGFloat width=item.subviews[0].intrinsicContentSize.width;
            widths.push_back(width); naturalWidth+=width;
        }
        // On narrow screens make room for a number and two Han characters
        // per choice before truncating long phrases. Keep a uniform row font.
        CGFloat scale=0;
        if(naturalWidth>available) {
            CGFloat minimum=0,compact=0,labels=0;
            for(NSUInteger i=0;i<items.count;++i) {
                CassotisCandidateButton *button=(CassotisCandidateButton *)items[i].subviews[0];
                CGFloat margins=16+button.trailingInset;
                CGFloat label=MIN(widths[i]-margins,ceil(button.font.pointSize*3.5));
                minimum+=label+margins;
                labels+=label; compact+=button.compactMargins;
            }
            if(minimum>available && labels>0) {
                CGFloat size=((NSButton *)items.firstObject.subviews[0]).font.pointSize;
                // Allow one point per label for pixel rounding. Keep the
                // removal target and the 12-point minimum at every scale.
                scale=MIN(1,MAX(12/size,(available-compact-items.count)/labels));
                naturalWidth=0;
                for(NSUInteger i=0;i<items.count;++i) {
                    CassotisCandidateButton *button=(CassotisCandidateButton *)items[i].subviews[0];
                    widths[i]=ceil((widths[i]-16-button.trailingInset)*scale)+button.compactMargins;
                    naturalWidth+=widths[i];
                }
            }
        }
        CGFloat low=available,high=available;
        if(naturalWidth>available) {
            low=0;
            for(int step=0;step<32;++step) {
                CGFloat cap=(low+high)/2,sum=0;
                for(CGFloat width:widths) sum+=MIN(width,cap);
                if(sum>available) high=cap; else low=cap;
            }
        }
        CGFloat x=padding,y=8+(self.rows.count-row)*self.rowHeight+5;
        if(NSInteger(row)==self.activeRowIndex) {
            self.activeRow.frame=NSMakeRect(4,y,self.bounds.size.width-8,self.rowHeight);
            self.activeRowIndicator.frame=NSMakeRect(1,4,2,MAX(0,self.rowHeight-8));
        }
        for(NSUInteger i=0;i<items.count;++i) {
            NSView *item=items[i]; CGFloat width=floor(MIN(widths[i],low));
            item.frame=NSMakeRect(x,y,self.vertical?inner:width,self.rowHeight);
            CassotisCandidateButton *button=(CassotisCandidateButton *)item.subviews[0];
            if(button.rowTextScale!=scale) { button.rowTextScale=scale; button.needsDisplay=YES; }
            item.subviews[0].frame=item.bounds;
            if(item.subviews.count>1) item.subviews[1].frame=NSMakeRect(MAX(0,width-22),0,MIN(22,width),self.rowHeight);
            x+=width+gap;
        }
    }
    self.separator.frame=NSMakeRect(padding,8+self.rowHeight+2,inner,1);
    self.footer.frame=NSMakeRect(padding,8,inner,self.rowHeight);
    CGFloat versionWidth=ceil(self.version.intrinsicContentSize.width);
    CGFloat brandWidth=20+5+versionWidth,brandX=MAX(0,inner-brandWidth);
    self.logo.frame=NSMakeRect(brandX,floor((self.rowHeight-20)/2),20,20);
    self.version.frame=NSMakeRect(brandX+25,floor((self.rowHeight-self.version.intrinsicContentSize.height)/2),
        versionWidth,self.version.intrinsicContentSize.height);
    CGFloat completionWidth=MAX(0,brandX-12);
    if(self.debugLabel) completionWidth=MIN(completionWidth,ceil(self.completion.intrinsicContentSize.width));
    self.completion.frame=NSMakeRect(0,0,completionWidth,self.rowHeight);
    if(self.illustration)
        [self.illustration placeAfter:self.completion.enabled?ceil(self.completion.intrinsicContentSize.width):0
            logoX:brandX height:self.rowHeight];
    if(self.debugLabel) {
        CGFloat left=self.completion.enabled?completionWidth+12:0;
        CGFloat labelWidth=ceil(self.debugLabel.intrinsicContentSize.width),available=MAX(0,inner-left);
        self.debugLabel.hidden=available<labelWidth;
        self.debugText.hidden=self.debugLabel.hidden;
        // A head-truncating label's intrinsic width omits the cell's text
        // insets: even two characters can become an ellipsis at that width.
        CGFloat naturalBodyWidth=self.debugText.stringValue.length?
            ceil([self.debugText.stringValue sizeWithAttributes:@{NSFontAttributeName:self.debugText.font}].width)+4:0;
        CGFloat bodyWidth=MIN(naturalBodyWidth,MAX(0,available-labelWidth-5));
        CGFloat bodyHeight=MIN(self.rowHeight,self.debugText.intrinsicContentSize.height);
        CGFloat labelHeight=MIN(self.rowHeight,self.debugLabel.intrinsicContentSize.height);
        self.debugText.frame=NSMakeRect(inner-bodyWidth,floor((self.rowHeight-bodyHeight)/2),bodyWidth,bodyHeight);
        self.debugLabel.frame=NSMakeRect(inner-bodyWidth-(bodyWidth>0?5:0)-labelWidth,
            floor((self.rowHeight-labelHeight)/2),labelWidth,labelHeight);
    }
}
@end

static NSString *str(const std::string &s) {
    return [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding] ?: @"";
}
static CassotisCandidateButton *candidateButton(NSString *prefix, NSString *text, NSString *comment,
    NSFont *font, NSColor *color, NSColor *muted, BOOL selected, const CassotisCandidateColors &colors,
    BOOL hidePrefix=NO) {
    CassotisCandidateButton *button=[[CassotisCandidateButton alloc] init];
    button.bordered=NO; button.focusRingType=NSFocusRingTypeNone;
    button.font=font; button.alignment=NSTextAlignmentLeft;
    NSMutableParagraphStyle *paragraph=[[NSMutableParagraphStyle alloc] init];
    paragraph.lineBreakMode=NSLineBreakByTruncatingTail;
    NSMutableAttributedString *title=[[NSMutableAttributedString alloc] initWithString:prefix
        attributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:hidePrefix?NSColor.clearColor:muted,
            NSParagraphStyleAttributeName:paragraph}];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:text
        attributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:paragraph}]];
    if(comment.length) [title appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  " stringByAppendingString:comment]
        attributes:@{NSFontAttributeName:[NSFont systemFontOfSize:MAX(11,font.pointSize-2)],
            NSForegroundColorAttributeName:muted,NSParagraphStyleAttributeName:paragraph}]];
    button.attributedTitle=title;
    button.toolTip=hidePrefix?[title.string substringFromIndex:prefix.length]:title.string;
    if(selected) { button.fillColor=colors.selection; button.strokeColor=colors.selectionBorder; }
    button.accessibilityValue=selected?@"已选中":@"";
    return button;
}
static NSString *displayComment(const std::string &raw) {
    NSString *comment=[str(raw) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!comment.length) return @"";
    // Match Windows format_candidate_line without changing partial commits.
    NSCharacterSet *pinyin=[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'"];
    return [comment rangeOfCharacterFromSet:pinyin.invertedSet].location==NSNotFound?@"":comment;
}
NSView *CassotisCandidateView(const cassotis::Result &r, CGFloat size, NSString *family,
    NSInteger theme, CGFloat maximumWidth, NSAppearance *appearance,
    id target, SEL selection, SEL deletion, NSUInteger revision, uint8_t completionKey) {
    auto colors=CassotisColors(theme,appearance);
    if([family isEqual:@"霞鹜文楷"] || [family isEqual:@"霞鶩文楷"]) family=@"LXGW WenKai";
    NSFont *font=family.length?[NSFontManager.sharedFontManager fontWithFamily:family traits:0 weight:5 size:size]:nil;
    if(!font) font=[NSFont systemFontOfSize:size];
    CassotisCandidateContent *background=[[CassotisCandidateContent alloc] init];
    background.appearance=[NSAppearance appearanceNamed:colors.dark?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
    background.wantsLayer=YES; background.layer.cornerRadius=8; background.layer.masksToBounds=YES;
    background.layer.backgroundColor=colors.background.CGColor;
    background.layer.borderColor=colors.border.CGColor; background.layer.borderWidth=1;
    background.accessibilityIdentifier=@"candidate-content";
    background.accessibilityLabel=[NSString stringWithFormat:@"候选，第 %d 页，共 %d 页",r.page+1,MAX(1,r.pages)];
    // Keep the footer even for empty, pending or changing completion results.
    // Use font metrics rather than the current strings to keep their height fixed.
    background.rowHeight=ceil(MAX(size*1.4,font.ascender-font.descender+font.leading))+8;
    background.vertical=r.vertical;
    std::vector<cassotis::CandidatePage> pages;
    if(!r.vertical) pages=r.candidatePages;
    if(pages.empty()) pages.push_back({r.page,r.candidates});
    NSMutableArray<NSArray<NSView *> *> *rows=[NSMutableArray array];
    CGFloat rowWidth=0;
    if(pages.size()>1) {
        NSView *active=[[NSView alloc] init]; active.wantsLayer=YES; active.layer.cornerRadius=5;
        active.layer.backgroundColor=blend(colors.background,colors.selection,0.4).CGColor;
        active.accessibilityIdentifier=@"candidate-active-row";
        [background addSubview:active]; background.activeRow=active;
        NSView *indicator=[[NSView alloc] init]; indicator.wantsLayer=YES;
        indicator.layer.backgroundColor=blend(colors.selectionBorder,colors.text,0.25).CGColor;
        indicator.layer.cornerRadius=1; indicator.accessibilityIdentifier=@"candidate-active-row-indicator";
        [active addSubview:indicator]; background.activeRowIndicator=indicator;
    }
    for(const auto &row:pages) {
        if(row.page==r.page) background.activeRowIndex=rows.count;
        NSMutableArray<NSView *> *items=[NSMutableArray array];
        CGFloat currentWidth=0; NSInteger i=0;
        if(row.page==0 && !r.rawInput.empty()) {
            BOOL selected=r.rawSelected && r.page==0;
            CassotisCandidateButton *button=candidateButton(@"",str(r.rawInput),@"",font,
                selected?colors.selectedText:colors.text,colors.weight,selected,colors);
            button.tag=-2; button.target=target; button.action=selection;
            button.accessibilityIdentifier=@"candidate-raw-input";
            button.accessibilityLabel=[@"英文，" stringByAppendingString:str(r.rawInput)];
            NSView *item=[[NSView alloc] init]; [item addSubview:button];
            [items addObject:item]; [background addSubview:item];
            currentWidth=button.intrinsicContentSize.width+4;
        }
    for(const auto &c:row.candidates) {
        if(i==9) break;
        BOOL active=row.page==r.page, selected=active && !r.rawSelected && i==r.selected;
        NSInteger tag=active?i:(NSInteger(row.page)+1)*16+i;
        // Keep the actual numbered prefix in the layout even on inactive rows.
        // Spaces have different advances and move every subsequent candidate
        // when the active row changes, especially with proportional fonts.
        NSString *prefix=(size_t)i<r.selectionKeys.size()?
            [NSString stringWithFormat:@"%c  ",r.selectionKeys[i]]:@"";
        NSColor *color=c.source==1?(selected?colors.selectedUser:colors.user):
            c.kind==1?(selected?colors.selectedCompound:colors.compound):(selected?colors.selectedText:colors.text);
        // Quick-input readings and Wubi codes are meaningful annotations.
        NSString *suffix=(c.source==2 || c.source==3)?str(c.comment):displayComment(c.comment);
        if(!c.reading.empty()) suffix=str(c.reading);
        if(row.page==0 && i==0 && !r.firstCandidateWubiCode.empty()) suffix=str(r.firstCandidateWubiCode);
        CassotisCandidateButton *button=candidateButton(prefix,str(c.text),suffix,
            font,color,selected?colors.selectedWeight:colors.weight,selected,colors,!active);
        if(c.source==4) {
            NSFont *emoji=[NSFont fontWithName:@"Apple Color Emoji" size:font.pointSize];
            if(emoji) {
                NSMutableAttributedString *title=[button.attributedTitle mutableCopy];
                [title addAttribute:NSFontAttributeName value:emoji range:NSMakeRange(prefix.length,str(c.text).length)];
                button.attributedTitle=title;
            }
        }
        button.tag=tag; button.target=target; button.action=selection;
        button.accessibilityLabel=[NSString stringWithFormat:@"候选 %ld，%@",(long)i+1,str(c.text)];
        if(suffix.length) button.accessibilityLabel=[button.accessibilityLabel stringByAppendingFormat:@"，%@",suffix];
        button.accessibilityIdentifier=active?[NSString stringWithFormat:@"candidate-%ld",(long)i]:
            [NSString stringWithFormat:@"candidate-page-%d-%ld",row.page,(long)i];
        NSView *item=[[NSView alloc] init]; [item addSubview:button];
        if(c.deletable) {
            button.trailingInset=14;
            CassotisCandidateRemoveButton *remove=[[CassotisCandidateRemoveButton alloc] init];
            remove.bordered=NO; remove.focusRingType=NSFocusRingTypeNone;
            remove.title=@"×"; remove.tag=tag; remove.target=target; remove.action=deletion;
            remove.enabled=target && deletion;
            remove.accessibilityLabel=[@"删除用户词：" stringByAppendingString:str(c.text)];
            remove.accessibilityIdentifier=active?[NSString stringWithFormat:@"candidate-delete-%ld",(long)i]:
                [NSString stringWithFormat:@"candidate-delete-page-%d-%ld",row.page,(long)i];
            remove.toolTip=remove.accessibilityLabel; [item addSubview:remove];
            if(target && deletion) {
                NSMenu *menu=[[NSMenu alloc] initWithTitle:@"用户词语"];
                NSMenuItem *command=[[NSMenuItem alloc] initWithTitle:@"删除此用户词语" action:deletion keyEquivalent:@""];
                command.target=target; command.representedObject=@[@(revision),@(tag)]; [menu addItem:command]; button.menu=menu;
            }
        }
        [items addObject:item];
        currentWidth+=button.intrinsicContentSize.width+(i?4:0); [background addSubview:item]; ++i;
    }
        if(r.vertical && items.count) {
            for(NSView *item in items) {
                rowWidth=MAX(rowWidth,item.subviews[0].intrinsicContentSize.width);
                [rows addObject:@[item]];
            }
        } else {
            rowWidth=MAX(rowWidth,currentWidth); [rows addObject:items];
        }
    }
    background.rows=rows;
    NSView *footer=[[NSView alloc] init]; footer.accessibilityIdentifier=@"candidate-completion-row";
    [background addSubview:footer]; background.footer=footer;
    NSString *key=completionKey==1?@"`":@"Tab";
    NSString *prefix=r.completion.empty()?@"":[key stringByAppendingString:@"  "];
    BOOL predictive=r.completionSource!=cassotis::CompletionSource::None &&
        r.completionSource!=cassotis::CompletionSource::ExactTailFallback &&
        r.completionSource!=cassotis::CompletionSource::CustomPhrase;
    NSString *completionPreview=r.completionSource==cassotis::CompletionSource::CustomPhrase?
        CassotisCustomPhrasePreview(str(r.completion)):str(r.completion);
    NSButton *completion=candidateButton(prefix,completionPreview,@"",font,predictive?colors.compound:colors.text,colors.muted,NO,colors);
    completion.tag=-1; completion.target=target; completion.action=selection;
    completion.enabled=!r.completion.empty(); completion.accessibilityIdentifier=@"candidate-completion";
    completion.accessibilityLabel=r.completion.empty()?@"暂无补全":[@"补全，" stringByAppendingString:completionPreview];
    [footer addSubview:completion]; background.completion=completion;
    NSString *logoPath=[NSBundle.mainBundle pathForResource:@"Cassotis" ofType:@"png"]?:@"resources/Cassotis.png";
    NSImage *logo=[[NSImage alloc] initWithContentsOfFile:logoPath];
    NSImageView *image=[[NSImageView alloc] init]; image.image=logo;
    image.imageScaling=NSImageScaleProportionallyUpOrDown;
    image.accessibilityIdentifier=@"candidate-brand-logo"; image.accessibilityLabel=CassotisShortName();
    [footer addSubview:image]; background.logo=image;
    NSTextField *version=[NSTextField labelWithString:[NSString stringWithFormat:@"(v%@)",CassotisDisplayVersion()]];
    version.font=[NSFont systemFontOfSize:11]; version.textColor=colors.muted;
    version.accessibilityIdentifier=@"candidate-version"; [footer addSubview:version]; background.version=version;
    if(r.debugContextEnabled) {
        NSString *label;
        switch(r.debugContextSource) {
            case cassotis::LeftContextSource::Segment: label=@"已选"; break;
            case cassotis::LeftContextSource::Document: label=@"文档"; break;
            case cassotis::LeftContextSource::Session: label=@"上屏"; break;
            default: label=r.debugContextReported?@"上文为空":@"未读到上文"; break;
        }
        NSString *body=[[str(r.debugContext) componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet]
            componentsJoinedByString:@" "];
        NSTextField *contextLabel=[NSTextField labelWithString:label];
        contextLabel.font=version.font; contextLabel.textColor=colors.muted;
        contextLabel.accessibilityIdentifier=@"candidate-debug-context-source";
        NSTextField *contextText=[NSTextField labelWithString:body];
        contextText.font=version.font; contextText.textColor=colors.text;
        contextText.alignment=NSTextAlignmentRight; contextText.lineBreakMode=NSLineBreakByTruncatingHead;
        contextText.cell.usesSingleLineMode=YES;
        contextText.accessibilityIdentifier=@"candidate-debug-context";
        contextText.accessibilityLabel=body;
        [footer addSubview:contextLabel]; [footer addSubview:contextText];
        background.debugLabel=contextLabel; background.debugText=contextText;
        image.hidden=YES; version.hidden=YES;
    }
    NSView *separator=[[NSView alloc] init]; separator.wantsLayer=YES; separator.layer.backgroundColor=colors.border.CGColor;
    [background addSubview:separator]; background.separator=separator;
    CGFloat footerWidth=completion.intrinsicContentSize.width+12+20+5+ceil(version.intrinsicContentSize.width);
    NSInteger artworkIndex=theme-8; // The illustrated themes start at 新茗.
    if(NSImage *art=r.debugContextEnabled?nil:themeIllustration(artworkIndex)) {
        CassotisCandidateArtwork *illustration=[[CassotisCandidateArtwork alloc] init];
        illustration.image=art;
        illustration.paper=colors.background;
        illustration.anchorX=artworkSpecs[artworkIndex].anchorX;
        illustration.heightScale=artworkSpecs[artworkIndex].heightScale;
        // Draw into the existing bottom padding, clipped by the panel.
        footer.clipsToBounds=NO;
        illustration.accessibilityIdentifier=@"candidate-illustration";
        [illustration setAccessibilityElement:NO];
        [footer addSubview:illustration positioned:NSWindowBelow relativeTo:completion];
        background.illustration=illustration;
    }
    background.preferredSize=NSMakeSize(MIN(maximumWidth,MAX(180,MAX(ceil(rowWidth),footerWidth)+16)),(rows.count+1)*background.rowHeight+21);
    [background setFrameSize:background.preferredSize]; [background setNeedsLayout:YES]; [background layoutSubtreeIfNeeded];
    return background;
}
