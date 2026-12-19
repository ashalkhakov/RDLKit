#import <Foundation/Foundation.h>
#import "RDLReport.h"

// Scaffolds a static report from a Word document; placeholders and MERGEFIELDs become expressions over a declared dataset.
// Textboxes get CanGrow = NO so a wrong height is visibly wrong rather than reflowing the page.
@interface RDLImporter : NSObject

// nil when the data is not a readable .docx.
+ (RDLReport *)reportFromDocxData:(NSData *)data error:(NSError **)error;

// Also returns notes for a person to review, in document order.
+ (RDLReport *)reportFromDocxData:(NSData *)data
                            notes:(NSArray<NSString *> **)outNotes
                            error:(NSError **)error;

@end
