// Attributed string <-> RDL Paragraphs/TextRuns.
#import <Foundation/Foundation.h>
#import "RDLKit.h"
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLItem;

@interface RDLRichTextResult : NSObject
// nil when the text needs paragraphs, or says nothing.
@property (nonatomic, readonly, strong) RDLValue *value;
// nil when the text is plain enough not to need Paragraphs.
@property (nonatomic, readonly, strong) NSMutableArray<RDLParagraph *> *paragraphs;
@end

@interface RDLRichTextCodec : NSObject

// Leaves `item` untouched, so a caller can apply the result through its own undoable path.
+ (RDLRichTextResult *)resultForAttributedString:(NSAttributedString *)text
                                            item:(RDLTextbox *)item;

// Falls back to the plain `value` when the item has no paragraphs.
// Marks a run that is an expression (its source), written back as a TextRun whose Value is that expression; editor-only.
RDLKITUI_EXPORT NSString * const RDLExpressionRunAttributeName;

+ (NSAttributedString *)attributedStringForItem:(RDLTextbox *)item;
// Paragraphs joined by a pilcrow, expressions tinted: for display only, it can't be typed back.
+ (NSAttributedString *)oneLineForItem:(RDLTextbox *)item;
+ (NSColor *)expressionTint;
+ (NSAttributedString *)expressionRun:(NSString *)source
                            baseStyle:(RDLStyle *)style;

// Sets `paragraphs` only when the text is genuinely rich, else `value`, so a plain textbox gains no Paragraphs.
+ (void)applyAttributedString:(NSAttributedString *)text toItem:(RDLTextbox *)item;

// Lets a caller tell a no-op edit from a real one.
+ (BOOL)attributedStringIsRich:(NSAttributedString *)text forItem:(RDLTextbox *)item;
@end

// Such a box can't be edited as one line without losing what is in it.
RDLKITUI_EXPORT BOOL RDLTextboxHoldsRichText(RDLTextbox *box);

