/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// RDLChecker's findings for the whole report, rechecked once changes stop arriving.
@interface RDLProblemsView : NSView
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
@property (nonatomic, strong) RDLEditingContext *context;
// Errors before warnings, in report order.
@property (nonatomic, readonly, copy) NSArray<RDLDiagnostic *> *problems;
@property (nonatomic, readonly, copy) NSString *status;
// Now rather than after the debounce.
- (void)check;
- (void)rowClicked:(id)sender;
@end
