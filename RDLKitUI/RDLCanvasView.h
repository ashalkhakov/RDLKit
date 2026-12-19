#import <AppKit/AppKit.h>
#import "RDLPageGeometry.h"

@class RDLEditingContext;

@interface RDLCanvasView : NSView
// Set after -initWithCoder: (the XIB builds the canvas); setting it wires up rendering, gestures and notifications.
@property (nonatomic, strong) RDLEditingContext *context;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)sizeToPage;
// Separate from the drag so it can be driven directly.
- (BOOL)dropBinding:(NSDictionary *)binding atPoint:(NSPoint)point;
// Lined up on the first selected, sized to it, or spread between the two furthest apart.
- (void)alignLeftEdges:(id)sender;
- (void)alignHorizontalCenters:(id)sender;
- (void)alignRightEdges:(id)sender;
- (void)alignTopEdges:(id)sender;
- (void)alignVerticalCenters:(id)sender;
- (void)alignBottomEdges:(id)sender;
- (void)makeSameWidth:(id)sender;
- (void)makeSameHeight:(id)sender;
- (void)makeSameSize:(id)sender;
- (void)distributeHorizontally:(id)sender;
- (void)distributeVertically:(id)sender;
- (RDLPageGeometry *)geometry;
@end
