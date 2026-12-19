/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// The report as editable RDL; applying replaces the report in one undo step, and unparsable text changes nothing.
@interface RDLSourceView : NSView
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
@property (nonatomic, strong) RDLEditingContext *context;

// Only a visible pane writes the report out (repeated NSXMLDocument builds damage the heap on GNUstep).
@property (nonatomic, assign, getter=isLive) BOOL live;

@property (nonatomic, copy) NSString *sourceText;
// Since last written or applied.
@property (nonatomic, readonly, getter=isEdited) BOOL edited;
// The parse error, or how things stand.
@property (nonatomic, readonly, copy) NSString *status;

// Does nothing while the text is edited.
- (void)reload;
// NO when it won't parse, leaving the report as it was and the reason in `status`.
- (BOOL)apply:(id)sender;
- (void)revert:(id)sender;
@end
