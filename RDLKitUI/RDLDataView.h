#import <AppKit/AppKit.h>

@class RDLDocument;

// Parameter values and a data summary for a render; defining them is the designer panes' job.
@interface RDLDataView : NSView
// Set after -initWithCoder:, as the view comes from a XIB.
@property (nonatomic, strong) RDLDocument *document;
- (instancetype)initWithFrame:(NSRect)frame document:(RDLDocument *)document;
- (void)paramChanged:(NSControl *)sender;
// The sender is a checkbox or the list's text view.
- (void)severalValuesChanged:(id)sender;
// Declared for checks.
- (void)controlTextDidChange:(NSNotification *)note;
- (void)reload;
@end
