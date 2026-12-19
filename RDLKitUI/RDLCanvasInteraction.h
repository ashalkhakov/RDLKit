// The canvas's mouse and keyboard gesture state machine.
#import <AppKit/AppKit.h>
#import "RDLPageGeometry.h"

@class RDLCanvasInteraction;
@class RDLEditingContext;
@class RDLItem;
@class RDLPageGeometry;

@protocol RDLCanvasInteractionHost <NSObject>
- (RDLPageGeometry *)interactionGeometry;
- (void)interactionNeedsRedraw;
// On mouse-up, once the double-click's event sequence is over.
- (void)interactionBeginEditingItem:(RDLItem *)item
                           itemRect:(NSRect)itemRect
                              point:(NSPoint)point;
- (void)interactionCommitEditing;
@end

@interface RDLCanvasInteraction : NSObject
- (instancetype)initWithContext:(RDLEditingContext *)context hostView:(NSView *)hostView;
@property (nonatomic, weak) id<RDLCanvasInteractionHost> host;

// Row and column -1 when none.
@property (nonatomic, readonly, strong) RDLItem *hoverTablix;
@property (nonatomic, readonly, assign) NSInteger hoverRow;
@property (nonatomic, readonly, assign) NSInteger hoverColumn;
// The drop column is -1 when no column is being dragged.
@property (nonatomic, readonly, strong) RDLTablix *dragTablix;
@property (nonatomic, readonly, assign) NSInteger dragColumnTarget;
// In model space; empty when none.
@property (nonatomic, readonly, assign) NSRect marqueeRect;
@property (nonatomic, readonly, copy) NSArray<NSValue *> *guides;

- (void)mouseDown:(NSEvent *)event;
- (void)mouseDragged:(NSEvent *)event;
- (void)mouseUp:(NSEvent *)event;
- (void)mouseMoved:(NSEvent *)event;
- (void)mouseExited;
// YES when consumed; anything else falls through to the responder chain.
- (BOOL)handleKeyDown:(NSEvent *)event;
@end
