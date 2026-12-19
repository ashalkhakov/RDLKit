#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal rich-text editor for a Textbox; OK writes paragraphs and value as one undo step. Returns YES if changed.
@interface RDLRichTextEditor : NSObject
+ (BOOL)runForTextbox:(RDLTextbox *)item context:(RDLEditingContext *)context;

// Built and filled but not shown, for checks. nil for a non-textbox.
+ (instancetype)editorForTextbox:(RDLTextbox *)item context:(RDLEditingContext *)context;

// Paper and default ink come from the item, not the desktop appearance, as report content is printed.
// Pill rules: a caret never rests inside an expression run; a selection crossing an edge takes it whole.
- (NSRange)textView:(NSTextView *)view
    willChangeSelectionFromCharacterRange:(NSRange)from
                         toCharacterRange:(NSRange)to;
- (void)insertExpression:(id)sender;

+ (NSColor *)paperColorForItem:(RDLTextbox *)item;
+ (NSColor *)inkColorForItem:(RDLTextbox *)item;

// `selection`, when given, returns the touched paragraphs' range in the result.
+ (NSAttributedString *)text:(NSAttributedString *)text
                     forItem:(RDLTextbox *)item
    changingParagraphsInRange:(NSRange)range
                        with:(void (^)(RDLParagraph *layout))change
                   selection:(NSRange *)selection;
- (void)listStyleChanged:(id)sender;
- (void)indent:(id)sender;
- (void)outdent:(id)sender;

// Exposed for checks.
+ (NSAttributedString *)attributedStringForItem:(RDLTextbox *)item;
+ (void)applyAttributedString:(NSAttributedString *)text toItem:(RDLTextbox *)item;
@end
