// RDLExpressionHelper — completion for RDL `=` expressions, in the spirit of
// an XPath editor: typing `Fields!`, `Parameters!`, `Globals!` or `User!` pops
// a member list, and elsewhere function names complete.
//
// The vocabulary and the `!`-accessor grammar are plain functions over an
// explicit scope, so they can be checked headlessly; only the field editor
// subclass and the "is this ordinary typing?" event test need AppKit state.
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// The vocabulary a completion runs against: the dataset's fields, and the
// report's parameters, text boxes, variables and code.
@interface RDLExpressionScope : NSObject
+ (instancetype)scopeWithReport:(RDLReport *)report dataSetName:(NSString *)dataSetName;
// What an expression on `item` can name: a data region's own dataset's fields.
+ (instancetype)scopeForItem:(RDLItem *)item inReport:(RDLReport *)report;
+ (instancetype)scopeWithFieldNames:(NSArray<NSString *> *)fieldNames
                     parameterNames:(NSArray<NSString *> *)parameterNames;
@property (nonatomic, readonly, copy) NSArray<NSString *> *fieldNames;
@property (nonatomic, readonly, copy) NSArray<NSString *> *parameterNames;
// ReportItems!Name.Value, Variables!Name.Value and Code.Name(...).
@property (nonatomic, copy) NSArray<NSString *> *reportItemNames;
@property (nonatomic, copy) NSArray<NSString *> *variableNames;
@property (nonatomic, copy) NSArray<NSString *> *codeFunctionNames;
@end

// Completions for the partial word in `charRange` of `text`.
NSArray<NSString *> *RDLExpressionCompletions(NSString *text, NSRange charRange,
                                              RDLExpressionScope *scope);

// YES when what was just typed should pop the list unprompted: an `!`
// collection accessor inside an `=` expression, or a member prefix after one.
BOOL RDLShouldAutoComplete(NSString *text, NSRange selectedRange);

// The completion range ending at `caret`: the member prefix plus, when the
// caret sits inside a `Coll!member` accessor, the collection name and the `!`.
// Cocoa's -complete: refuses an empty partial-word range (it just beeps), so
// keeping the collection in the range is what makes completion work right
// after the `!`. Returns {NSNotFound, 0} when not applicable.
NSRange RDLExpressionCompletionRange(NSString *text, NSUInteger caret);

// The built-in function vocabulary: every function the catalogue lists, and
// the language's own words.
NSArray<NSString *> *RDLExpressionFunctionNames(void);

// YES when the current event is ordinary typing. Auto-completion must not
// re-trigger for deletions or the arrow keys that navigate the completion
// list (Cocoa re-posts controlTextDidChange: for those).
BOOL RDLIsTypingEvent(void);

// Field editor that scopes user completion to the RDL expression grammar.
// Install from the window delegate's -windowWillReturnFieldEditor:toObject:.
//
// It also carries its OWN undo manager. A field editor with allowsUndo
// registers typing undo on whatever -undoManager returns, which by default is
// the window's -- and the designer's window vends the document's undo manager
// so Cmd+Z undoes report edits. Sharing the two breaks both: the document's
// manager groups explicitly rather than per event, and AppKit's registration
// throws against it, swallowing the keystroke. Keeping typing undo local also
// gives the better behaviour: Cmd+Z in a field undoes typing, Cmd+Z elsewhere
// undoes the document.
@interface RDLExpressionFieldEditor : NSTextView
// Call when the editor is handed to a different control, so typing undo does
// not reach back into the field previously being edited.
- (void)resetTypingUndo;
@end

// GNUstep declares the completion delegate's index as `int *`, Cocoa as
// `NSInteger *`.
#ifdef GNUSTEP
typedef int RDLCompletionIndex;
#else
typedef NSInteger RDLCompletionIndex;
#endif
