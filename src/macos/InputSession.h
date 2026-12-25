#import <AppKit/AppKit.h>
#include "EngineClient.hpp"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *CassotisSocketPath(void);
FOUNDATION_EXPORT void CassotisStartEngine(void);
FOUNDATION_EXPORT void CassotisStopEngine(void);
// Automatic English is temporary. Explicit per-application choices can
// additionally be persisted by the user.
FOUNDATION_EXPORT NSString *const CassotisEnglishApplicationsKey;
FOUNDATION_EXPORT NSString *CassotisEnglishApplications(void);
FOUNDATION_EXPORT void CassotisSetEnglishApplications(NSString *names);
FOUNDATION_EXPORT NSString *const CassotisInputModeByApplicationKey;
FOUNDATION_EXPORT NSString *const CassotisRememberInputModeKey;
FOUNDATION_EXPORT BOOL CassotisRememberInputModeEnabled(void);
FOUNDATION_EXPORT void CassotisSetRememberInputModeEnabled(BOOL enabled);
FOUNDATION_EXPORT NSString *const CassotisInputModeHintKey;
FOUNDATION_EXPORT BOOL CassotisInputModeHintEnabled(void);
FOUNDATION_EXPORT void CassotisSetInputModeHintEnabled(BOOL enabled);
FOUNDATION_EXPORT NSString *const CassotisCandidateAtInputStartKey;
FOUNDATION_EXPORT BOOL CassotisCandidateAtInputStartEnabled(void);
FOUNDATION_EXPORT void CassotisSetCandidateAtInputStartEnabled(BOOL enabled);
// Called on the main thread by the system input-source notification observer.
FOUNDATION_EXPORT void CassotisInputSourceDidChange(void);
// Records the mode for the application that is frontmost right now; used by
// switch paths that run without an active input session.
FOUNDATION_EXPORT void CassotisRememberInputModeForFrontmostApplication(uint8_t mode);
cassotis::Key CassotisTranslateKey(NSEvent *event, BOOL release);
void CassotisNotePassthrough(std::string &delta, const cassotis::Key &key);
uint16_t CassotisShortcutKey(const cassotis::Key &key);
// System-wide counts and latest times of key and mouse-button presses (inputs)
// and of modifier changes. Times are in system uptime, like NSEvent timestamps.
// steady is NO when events kept arriving between the reads, so that a count
// may not match its time.
struct CassotisInputActivity {
    uint32_t inputs=0, modifiers=0;
    NSTimeInterval lastInput=0, lastModifier=0;
    BOOL steady=YES;
};
// Tracks only a digit delivered by this session. Fresh global counters detect
// input consumed before IMK. When system statistics lag, require a verified
// caret and the same digit immediately before it instead.
struct CassotisDecimalInput {
    uint16_t digit=0;
    NSUInteger expectedCaret=NSNotFound;
    CassotisInputActivity activity;
    NSTimeInterval timestamp=0;
};
uint16_t CassotisPrecedingDigit(const CassotisDecimalInput &previous,
    const CassotisInputActivity &activity, NSRange selection,
    NSTimeInterval timestamp=0, BOOL matchingText=NO);
struct CassotisModifierTap {
    BOOL watched=NO, single=NO; uint32_t inputs=0;
    NSTimeInterval pressed=0, handled=0, lastInput=0;
};
extern CassotisInputActivity (*CassotisInputActivitySource)(NSTimeInterval now);
// earlier is the newest sample read before this modifier event was handled.
// A sample never read is all zeros, which is what the counters were at login.
CassotisModifierTap CassotisBeginModifierTap(const CassotisInputActivity &earlier,
    const CassotisInputActivity &activity, NSTimeInterval pressed, NSTimeInterval now);
BOOL CassotisModifierTapInterrupted(const CassotisModifierTap &tap, const CassotisInputActivity &activity,
    NSTimeInterval released, NSTimeInterval now);
BOOL CassotisClientCaretRect(id client, NSRect *rect);
NSWindowLevel CassotisClientPanelLevel(id client);
NSRect CassotisPanelFrameAtCaret(NSRect caret, NSSize size, NSRect visible);
NSRect CassotisInputModeFrameAtCaret(NSRect caret, NSSize size, NSRect visible,
    NSArray<NSValue *> *accessories, NSRect current);

@interface CassotisInputModePanel : NSPanel
- (BOOL)showMode:(uint8_t)mode client:(id)client;
- (BOOL)showMode:(uint8_t)mode client:(id)client hold:(NSTimeInterval)hold;
- (void)dismiss;
@end

@interface CassotisSymbolPanel : NSPanel
@property(nonatomic, copy, nullable) BOOL (^pick)(NSString *symbol);
@property(nonatomic, copy, nullable) void (^cancelSelection)(void);
- (void)showAt:(NSRect)caret level:(NSWindowLevel)level traditional:(BOOL)traditional;
- (BOOL)handleKey:(NSEvent *)event;
@end

@interface CassotisCandidatePanel : NSPanel
@property(nonatomic) uint8_t completionKey;
@property(nonatomic, copy, nullable) void (^selection)(NSInteger index);
@property(nonatomic, copy, nullable) void (^deletion)(NSInteger index);
@property(nonatomic, copy, nullable) NSMenu * _Nullable (^contextMenu)(void);
@property(nonatomic, readonly) BOOL trackingMenu;
- (void)beginCompositionWithClient:(id)client;
- (void)showResult:(const cassotis::Result &)result client:(id)client;
@end

@interface CassotisInputSession : NSObject
@property(nonatomic, strong, nullable) id client;
@property(nonatomic, readonly) NSString *preedit;
@property(nonatomic, readonly) CassotisCandidatePanel *panel;
@property(nonatomic, readonly, nullable) CassotisSymbolPanel *symbolPanel;
@property(nonatomic, readonly) CassotisInputModePanel *modePanel;
- (void)activate:(id)client;
- (BOOL)activateFromNotification:(id)client;
- (NSDictionary<NSAttributedStringKey, id> *)markedTextAttributesForRange:(NSRange)range;
- (void)deactivate;
- (BOOL)handleEvent:(NSEvent *)event;
- (void)commit;
- (void)cancel;
- (void)selectCandidate:(NSInteger)index;
- (void)deleteCandidate:(NSInteger)index;
- (void)showSettings;
- (void)showSymbols;
- (void)toggle:(NSInteger)action;
- (NSMenu *)modeMenuWithTarget:(id)target action:(SEL)action;
- (NSMenu *)inputMenu;
@end
NS_ASSUME_NONNULL_END
