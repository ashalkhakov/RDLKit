// Reads a text run's value as HTML (MarkupType=HTML): the subset SSRS reads; other tags and attributes are dropped, their text kept.
#import <Foundation/Foundation.h>
#import "RDLReport.h"

@interface RDLMarkup : NSObject

// Returns YES when the markup ended with a block closed, so what follows starts a new line. `fontSize` is in points.
+ (BOOL)appendMarkupOfRun:(RDLLaidOutRun *)run
                paragraph:(RDLLaidOutParagraph *)paragraph
                 fontSize:(CGFloat)fontSize
             toParagraphs:(NSMutableArray<RDLLaidOutParagraph *> *)paragraphs;

@end
