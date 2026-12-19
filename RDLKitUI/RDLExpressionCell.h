/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// A table cell for a literal or expression: coloured like the inspector's fields, with an f(x) button that opens the editor.
@interface RDLExpressionCell : NSTextFieldCell
// Sent with the cell as sender; the table's -clickedRow/-clickedColumn say which.
@property (nonatomic, weak) id buttonTarget;
@property (nonatomic, assign) SEL buttonAction;
+ (NSRect)buttonRectInFrame:(NSRect)frame;
@end
