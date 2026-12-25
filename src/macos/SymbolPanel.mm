#import "InputSession.h"
#import "CandidateAppearance.h"
#import <Carbon/Carbon.h>

namespace {
constexpr NSInteger columns=8, rows=6;
constexpr CGFloat width=506, height=371;
// Keep multi-character quick-input entries (一、, mL/h etc.) as single
// buttons. The first six grids begin with their corresponding u commands.
NSArray<NSArray<NSString *> *> *symbols() {
    static NSArray *groups;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        groups=@[@[],
            [@"★|☆|●|○|◆|◇|■|□|▲|△|▼|▽|✓|✗|√|×|※|∞|©|®|™|…|§|¶|·|◎|⊙|⊕|⊗|♥|♡|♠|♣|♦|♩|♪|♫|♬|☀|☁|☂|☏|☎|☑|☒|✦|✧|✿" componentsSeparatedByString:@"|"],
            [@"①|②|③|④|⑤|⑥|⑦|⑧|⑨|⑩|⑪|⑫|⑬|⑭|⑮|⑯|⑰|⑱|⑲|⑳|一、|二、|三、|四、|五、|六、|七、|八、|九、|十、|Ⅰ|Ⅱ|Ⅲ|Ⅳ|Ⅴ|Ⅵ|Ⅶ|Ⅷ|Ⅸ|Ⅹ|Ⅺ|Ⅻ" componentsSeparatedByString:@"|"],
            [@"±|×|÷|≠|≈|≡|≤|≥|∞|√|∑|∏|∫|∂|∆|∇|∈|∉|⊂|⊆|∪|∩|∅|∀|∃|∴|∵|∠|⊥|∥|°|π|²|³|∝|∽|≌|≮|≯|⊃|⊇|∮|∟|⊿|∧|∨|∓|¹" componentsSeparatedByString:@"|"],
            [@"←|→|↑|↓|↔|↕|↖|↗|↙|↘|⇐|⇒|⇔|⇑|⇓|↩|↪|↤|↦|↥|↧|↰|↱|↲|↳|↴|↵|↶|↷|↺|↻|⇄|⇆|⇅|⇵|⇋|⇌|⇠|⇢|⇡|⇣|⇦|⇨|⇧|⇩|➔|➜|➝" componentsSeparatedByString:@"|"],
            [@"℃|℉|°|‰|％|㎡|㎥|㎜|㎝|㎞|㎎|㎏|μm|mL|kWh|Ω|μ|￥|€|£|¢|¥|₩|₽|₹|₫|฿|₱|₿|mm|cm|km|m²|m³|mg|kg|mL/h|Hz|kHz|MHz|V|mA|W|kW|Pa|MPa|mol|dB" componentsSeparatedByString:@"|"],
            [@"，|。|、|；|：|？|！|“|”|‘|’|（|）|《|》|〈|〉|【|】|〔|〕|「|」|『|』|…|—|·|～|﹏|‥|‧|•|‖|‵|′|″|〃|〆|〖|〗|﹙|﹚|﹝|﹞|﹛|﹜|／" componentsSeparatedByString:@"|"],
            [@"α|β|γ|δ|ε|ζ|η|θ|ι|κ|λ|μ|ν|ξ|ο|π|ρ|σ|τ|υ|φ|χ|ψ|ω|Α|Β|Γ|Δ|Ε|Ζ|Η|Θ|Ι|Κ|Λ|Μ|Ν|Ξ|Ο|Π|Ρ|Σ|Τ|Υ|Φ|Χ|Ψ|Ω" componentsSeparatedByString:@"|"],
            [@"ā|á|ǎ|à|ē|é|ě|è|ī|í|ǐ|ì|ō|ó|ǒ|ò|ū|ú|ǔ|ù|ǖ|ǘ|ǚ|ǜ|ü|ê|ń|ň|ǹ|ḿ|ɑ|ɡ" componentsSeparatedByString:@"|"],
            [@"─|│|┌|┐|└|┘|├|┤|┬|┴|┼|━|┃|┏|┓|┗|┛|┣|┫|┳|┻|╋|═|║|╔|╗|╚|╝|╠|╣|╦|╩|╬|╭|╮|╰|╯|╱|╲|╳|┄|┅|┆|┇|░|▒|▓|█" componentsSeparatedByString:@"|"]];
    });
    return groups;
}
NSMutableArray<NSString *> *recent() {
    static NSMutableArray *list=[NSMutableArray array];
    return list;
}
}

@interface CassotisSymbolButton : NSButton
@property(nonatomic) BOOL chosen;
@property(nonatomic,strong) NSColor *fill, *outline;
@end
@implementation CassotisSymbolButton {
    NSTrackingArea *_area;
    BOOL _hover;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event { (void)event; return YES; }
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(_area) [self removeTrackingArea:_area];
    _area=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited|NSTrackingActiveAlways|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:_area];
}
- (void)refresh {
    self.layer.backgroundColor=(self.chosen?_fill:(_hover?[_fill colorWithAlphaComponent:0.65]:NSColor.clearColor)).CGColor;
    self.layer.borderColor=_outline.CGColor;
    self.layer.borderWidth=self.chosen?1:0;
}
- (void)mouseEntered:(NSEvent *)event { (void)event; _hover=YES; [self refresh]; }
- (void)mouseExited:(NSEvent *)event { (void)event; _hover=NO; [self refresh]; }
@end

@implementation CassotisSymbolPanel {
    CassotisCandidateColors _colors;
    NSArray<NSString *> *_labels, *_items;
    NSMutableArray<CassotisSymbolButton *> *_categories, *_cells;
    NSTextField *_footer, *_empty;
    NSInteger _group, _selected;
    BOOL _traditional;
}
- (instancetype)init {
    self=[super initWithContentRect:NSMakeRect(0,0,width,height)
        styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    if(self) {
        self.floatingPanel=YES; self.hidesOnDeactivate=NO; self.releasedWhenClosed=NO;
        self.hasShadow=YES; self.opaque=NO; self.backgroundColor=NSColor.clearColor;
        self.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|
            NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorIgnoresCycle;
    }
    return self;
}
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
- (NSTextField *)label:(NSString *)title rect:(NSRect)rect {
    NSTextField *label=[NSTextField labelWithString:title];
    label.frame=rect; label.textColor=_colors.muted; label.font=[NSFont systemFontOfSize:12];
    [self.contentView addSubview:label]; return label;
}
- (CassotisSymbolButton *)button:(NSString *)title rect:(NSRect)rect action:(SEL)action tag:(NSInteger)tag {
    CassotisSymbolButton *button=[[CassotisSymbolButton alloc] initWithFrame:rect];
    button.bordered=NO; button.focusRingType=NSFocusRingTypeNone;
    button.title=title; button.tag=tag; button.target=self; button.action=action;
    button.font=[NSFont systemFontOfSize:13]; button.contentTintColor=_colors.text;
    button.wantsLayer=YES; button.layer.cornerRadius=6;
    button.fill=_colors.selection; button.outline=_colors.selectionBorder;
    [self.contentView addSubview:button]; return button;
}
- (void)refresh {
    for(CassotisSymbolButton *button in _categories) {
        button.chosen=button.tag==_group; [button refresh];
    }
    for(CassotisSymbolButton *button in _cells) {
        button.chosen=button.tag==_selected; [button refresh];
    }
    _footer.stringValue=_traditional?@"方向鍵移動　空格或 Return 插入　Esc 關閉":
        @"方向键移动　空格或 Return 插入　Esc 关闭";
}
- (void)selectGroup:(NSInteger)group {
    _group=group; _selected=-1;
    // Snapshot recent items so repeated clicks never move a target.
    _items=group?symbols()[group]:[recent() copy];
    _empty.hidden=_items.count>0;
    for(CassotisSymbolButton *button in _cells) {
        button.hidden=button.tag>=(NSInteger)_items.count;
        if(button.hidden) continue;
        NSString *value=_items[button.tag];
        button.font=[NSFont systemFontOfSize:value.length>=3?14:(value.length==2?17:21)];
        button.title=value; button.accessibilityLabel=value;
    }
    [self refresh];
}
- (void)category:(NSButton *)button {
    if([button isDescendantOf:self.contentView]) [self selectGroup:button.tag];
}
- (void)insertSelection {
    if(_selected<0 || _selected>=(NSInteger)_items.count) return;
    NSString *value=_items[_selected];
    if(!self.pick || !self.pick(value)) {
        _footer.stringValue=_traditional?@"無法插入，請重新選擇輸入位置":@"无法插入，请重新选择输入位置";
        return;
    }
    [recent() removeObject:value]; [recent() insertObject:value atIndex:0];
    if(recent().count>NSUInteger(columns*rows)) [recent() removeLastObject];
}
- (void)cellPressed:(NSButton *)button {
    if(![button isDescendantOf:self.contentView] || button.hidden) return;
    _selected=button.tag; [self refresh]; [self insertSelection];
}
- (void)dismiss:(id)sender {
    [self orderOut:sender];
    if(self.cancelSelection) self.cancelSelection();
}
- (void)showAt:(NSRect)caret level:(NSWindowLevel)level traditional:(BOOL)traditional {
    _traditional=traditional;
    _labels=traditional?@[@"最近使用",@"特殊符號",@"數字序號",@"數學符號",@"箭頭",@"單位及貨幣",@"中文標點",@"希臘字母",@"拼音音標",@"製表符號"]:
        @[@"最近使用",@"特殊符号",@"数字序号",@"数学符号",@"箭头",@"单位及货币",@"中文标点",@"希腊字母",@"拼音音标",@"制表符号"];
    _colors=CassotisColors(CassotisCandidateTheme(NSUserDefaults.standardUserDefaults),NSApp.effectiveAppearance);
    _categories=[NSMutableArray array]; _cells=[NSMutableArray array];
    NSView *content=[[NSView alloc] initWithFrame:NSMakeRect(0,0,width,height)];
    content.appearance=[NSAppearance appearanceNamed:_colors.dark?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
    content.wantsLayer=YES; content.layer.cornerRadius=12; content.layer.borderWidth=1;
    content.layer.borderColor=_colors.border.CGColor; content.layer.backgroundColor=_colors.background.CGColor;
    content.accessibilityIdentifier=@"symbol-panel";
    self.contentView=content; self.level=level;
    self.accessibilityLabel=traditional?@"符號大全":@"符号大全";
    NSTextField *title=[self label:self.accessibilityLabel rect:NSMakeRect(21,height-36,145,24)];
    title.textColor=_colors.text; title.font=[NSFont systemFontOfSize:16 weight:NSFontWeightSemibold];
    NSButton *close=[self button:@"×" rect:NSMakeRect(width-40,height-38,27,27) action:@selector(dismiss:) tag:0];
    close.font=[NSFont systemFontOfSize:19]; close.accessibilityLabel=traditional?@"關閉":@"关闭";
    close.accessibilityIdentifier=@"symbol-close";
    for(NSInteger i=0;i<(NSInteger)_labels.count;++i) {
        auto button=[self button:_labels[i] rect:NSMakeRect(11,height-75-28*i,98,27) action:@selector(category:) tag:i];
        button.accessibilityIdentifier=[NSString stringWithFormat:@"symbol-group-%ld",(long)i];
        [_categories addObject:button];
    }
    for(NSInteger i=0;i<columns*rows;++i) {
        auto button=[self button:@"" rect:NSMakeRect(126+(i%columns)*46,height-92-(i/columns)*47,42,42)
            action:@selector(cellPressed:) tag:i];
        button.accessibilityIdentifier=[NSString stringWithFormat:@"symbol-%ld",(long)i];
        [_cells addObject:button];
    }
    for(NSValue *value in @[[NSValue valueWithRect:NSMakeRect(116,44,1,279)],
                            [NSValue valueWithRect:NSMakeRect(16,36,width-32,1)]]) {
        NSView *line=[[NSView alloc] initWithFrame:value.rectValue];
        line.wantsLayer=YES; line.layer.backgroundColor=_colors.border.CGColor; [content addSubview:line];
    }
    _empty=[self label:traditional?@"暫無最近使用的符號":@"暂无最近使用的符号" rect:NSMakeRect(128,176,359,21)];
    _empty.alignment=NSTextAlignmentCenter;
    _footer=[self label:@"" rect:NSMakeRect(20,8,width-40,19)];
    [self selectGroup:recent().count?0:1];
    NSScreen *screen=NSScreen.mainScreen;
    for(NSScreen *candidate in NSScreen.screens)
        if(NSPointInRect(caret.origin,candidate.frame)) { screen=candidate; break; }
    NSRect frame=CassotisPanelFrameAtCaret(caret,NSMakeSize(width,height),screen.visibleFrame);
    [self setFrame:frame display:NO]; content.bounds=NSMakeRect(0,0,width,height);
    [self orderFrontRegardless];
}
- (BOOL)handleKey:(NSEvent *)event {
    if(!self.visible || event.type!=NSEventTypeKeyDown ||
        (event.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagOption|NSEventModifierFlagControl))) return NO;
    NSInteger key=event.keyCode;
    BOOL insert=key==kVK_Return || key==kVK_ANSI_KeypadEnter || key==kVK_Space;
    if(!insert && key!=kVK_LeftArrow && key!=kVK_RightArrow && key!=kVK_UpArrow &&
       key!=kVK_DownArrow && key!=kVK_Escape) {
        [self orderOut:nil]; return NO; // includes Shift+letter, Tab and Backspace
    }
    if(event.modifierFlags&NSEventModifierFlagShift) return NO;
    if(key==kVK_Escape) { [self dismiss:nil]; return YES; }
    if(insert && event.isARepeat) return YES;
    if(_selected<0) {
        if(key==kVK_UpArrow && _group>0) [self selectGroup:_group-1];
        else if(key==kVK_DownArrow && _group+1<(NSInteger)_labels.count) [self selectGroup:_group+1];
        else if((insert || key==kVK_RightArrow) && _items.count) _selected=0;
    } else {
        NSInteger col=_selected%columns, last=(NSInteger)_items.count-1;
        if(insert) { [self insertSelection]; return YES; }
        if(key==kVK_LeftArrow) _selected=col?_selected-1:-1;
        if(key==kVK_RightArrow && col+1<columns && _selected<last) ++_selected;
        if(key==kVK_UpArrow && _selected>=columns) _selected-=columns;
        if(key==kVK_DownArrow && _selected-col+columns<=last) _selected=MIN(last,_selected+columns);
    }
    [self refresh]; return YES;
}
@end
