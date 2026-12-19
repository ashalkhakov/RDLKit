// RDL style to AppKit text attributes, shared by the canvas, the rich-text editor and the preview.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "RDLReport.h"
#import "RDLReport.h"

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

@class RDLStyle;
@class RDLParagraphLayout;
@class RDLLaidOutParagraph;

// Marks a list item's marker (value: its text) and each paragraph's characters with its RDLParagraphLayout.
RDLKIT_EXPORT NSString *const RDLListMarkerAttributeName;
RDLKIT_EXPORT NSString *const RDLParagraphLayoutAttributeName;

@interface RDLTextAttributes : NSObject

// `scale` multiplies the point size: the canvas's zoom, else 1.
+ (NSFont *)fontForStyle:(RDLStyle *)style scale:(CGFloat)scale;

// RDLTextAlignUnspecified and General both mean Left.
+ (NSTextAlignment)textAlignmentForAlign:(RDLTextAlign)align;
+ (RDLTextAlign)alignForTextAlignment:(NSTextAlignment)alignment;

+ (NSDictionary *)attributesForStyle:(RDLStyle *)style
                      paragraphAlign:(RDLTextAlign)paragraphAlign
                               scale:(CGFloat)scale;

+ (NSAttributedString *)attributedStringForText:(NSString *)text
                                          style:(RDLStyle *)style
                                          scale:(CGFloat)scale;

// @"" for a paragraph that is not a list item; numbering restarts after one.
+ (NSArray<NSString *> *)listMarkersForParagraphs:(NSArray<RDLParagraphLayout *> *)paragraphs;

// In points from the text's left.
+ (void)indentsForParagraph:(RDLParagraphLayout *)paragraph
                  firstLine:(CGFloat *)firstLine
                  otherLines:(CGFloat *)otherLines;

// Each break carries the preceding paragraph's alignment so it does not re-align the line above.
+ (NSAttributedString *)attributedStringForParagraphs:(NSArray<RDLLaidOutParagraph *> *)paragraphs
                                            baseStyle:(RDLStyle *)baseStyle
                                                scale:(CGFloat)scale;

// Drawn as SSRS does, the rect made tall enough because -drawInRect: clips (Cocoa) or lifts (GNUstep) otherwise; lines wholly outside `box` are skipped so a PDF does not hold hidden text. Flipped view.
+ (void)drawText:(NSAttributedString *)text inTextRect:(NSRect)textRect clippedTo:(NSRect)box;
@end
