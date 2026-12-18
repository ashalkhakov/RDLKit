// RDLRichTextCodec — attributed string ⇄ RDL Paragraphs/TextRuns.
//
// Lifted out of the designer's modal rich-text editor, where it was tangled up
// with panel construction and therefore untestable: the existing rich-text
// checks cover the writer/parser round trip but never touched this conversion,
// which is the part with the interesting decisions in it (what counts as
// "rich enough" to need Paragraphs at all, and which run attributes differ
// from the textbox's own style).
#import <Foundation/Foundation.h>
#import "RDLKit.h"
#import <AppKit/AppKit.h>
#import "RDLKit.h"

/* RDLKitUI's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLItem;

// What an attributed string implies for an item, computed without touching it.
@interface RDLRichTextResult : NSObject
// The box's value when the text is plain enough to be one; nil when it needs
// paragraphs, or says nothing.
@property (nonatomic, readonly, strong) RDLValue *value;
// nil when the text is plain enough not to need Paragraphs.
@property (nonatomic, readonly, strong) NSMutableArray<RDLParagraph *> *paragraphs;
@end

@interface RDLRichTextCodec : NSObject

// The values `text` implies for `item`, leaving `item` untouched. Needed so a
// mutation layer can apply them through its own undoable path.
+ (RDLRichTextResult *)resultForAttributedString:(NSAttributedString *)text
                                            item:(RDLTextbox *)item;

// Model → editable text. Falls back to the plain `value` when the item has no
// paragraphs.
// Marks a run that IS an expression rather than one whose text happens to
// begin with "=". Its value is the expression source, which is also what the
// run displays, so the editor can show it as a pill and write it back as a
// TextRun whose Value is that expression -- which is what RDL means by an
// expression inside rich text. Not a kit attribute: the renderer never sees
// one, because the layout engine evaluates every run before anything is drawn.
RDLKITUI_EXPORT NSString * const RDLExpressionRunAttributeName;

+ (NSAttributedString *)attributedStringForItem:(RDLTextbox *)item;
// The same text on one line, for showing a text box's contents in a field:
// every paragraph joined by a pilcrow, and each expression tinted as the
// rich-text editor tints it, so an expression reads as one thing there too.
// For reading, never for editing -- what it shows cannot be typed back.
+ (NSAttributedString *)oneLineForItem:(RDLTextbox *)item;
// The tint an expression run is shown with, wherever one is shown.
+ (NSColor *)expressionTint;
// An expression as a run of its own, ready to be inserted at the caret.
+ (NSAttributedString *)expressionRun:(NSString *)source
                            baseStyle:(RDLStyle *)style;

// Text → model. Sets `paragraphs` when the text is genuinely rich -- more than
// one run, a run that differs from the item's style, a paragraph that differs
// in alignment, or an expression on one of several lines -- and `value`
// otherwise. Plain text stays a plain `value`, so an untouched textbox does not
// grow a Paragraphs element it does not need.
+ (void)applyAttributedString:(NSAttributedString *)text toItem:(RDLTextbox *)item;

// YES when `text` would need Paragraphs to represent it faithfully against
// `item`'s style. Exposed so a caller can tell a no-op edit from a real one.
+ (BOOL)attributedStringIsRich:(NSAttributedString *)text forItem:(RDLTextbox *)item;
@end

// Whether a text box holds more than a plain value: an expression inside its
// text, or runs styled apart from the box. Such a box cannot be shown or
// edited as one line of text without throwing away what is in it -- the
// inspector's Value field would read the words with the expressions missing,
// and writing that back would be the loss -- so it is edited as rich text and
// the field says so.
RDLKITUI_EXPORT BOOL RDLTextboxHoldsRichText(RDLTextbox *box);

