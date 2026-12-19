// Completion for RDL `=` expressions: members after `Fields!` and the like, function names elsewhere.
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@interface RDLExpressionScope : NSObject
+ (instancetype)scopeWithReport:(RDLReport *)report dataSetName:(NSString *)dataSetName;
+ (instancetype)scopeForItem:(RDLItem *)item inReport:(RDLReport *)report;
+ (instancetype)scopeWithFieldNames:(NSArray<NSString *> *)fieldNames
                     parameterNames:(NSArray<NSString *> *)parameterNames;
@property (nonatomic, readonly, copy) NSArray<NSString *> *fieldNames;
@property (nonatomic, readonly, copy) NSArray<NSString *> *parameterNames;
@property (nonatomic, copy) NSArray<NSString *> *reportItemNames;
@property (nonatomic, copy) NSArray<NSString *> *variableNames;
@property (nonatomic, copy) NSArray<NSString *> *codeFunctionNames;
@end

NSArray<NSString *> *RDLExpressionCompletions(NSString *text, NSRange charRange,
                                              RDLExpressionScope *scope);

BOOL RDLShouldAutoComplete(NSString *text, NSRange selectedRange);

// Includes the collection and `!`: Cocoa's -complete: beeps on an empty partial-word range. {NSNotFound, 0} when n/a.
NSRange RDLExpressionCompletionRange(NSString *text, NSUInteger caret);

NSArray<NSString *> *RDLExpressionFunctionNames(void);

// Deletions and arrow keys must not re-trigger completion (Cocoa re-posts controlTextDidChange: for those).
BOOL RDLIsTypingEvent(void);

// Field editor scoping completion to the RDL grammar; install from -windowWillReturnFieldEditor:toObject:.
// Has its own undo manager: AppKit's per-event typing undo throws against the document's explicitly grouped one.
@interface RDLExpressionFieldEditor : NSTextView
// So typing undo doesn't reach the previously edited field.
- (void)resetTypingUndo;
@end

// GNUstep declares the completion delegate's index as `int *`, Cocoa as `NSInteger *`.
#ifdef GNUSTEP
typedef int RDLCompletionIndex;
#else
typedef NSInteger RDLCompletionIndex;
#endif
