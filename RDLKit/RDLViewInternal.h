/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Shared with the backends that draw an item as a picture, and no one else.
#import "RDLView.h"
@class RDLLaidOutItem;

@interface RDLView (RDLItemDrawing)
// In the current context, which must be flipped. A non-empty `cut` also leaves out text lines outside it.
- (void)drawItem:(RDLLaidOutItem *)item inRect:(NSRect)rect cutTo:(NSRect)cut;
@end
