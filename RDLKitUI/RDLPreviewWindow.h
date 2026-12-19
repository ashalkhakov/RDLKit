/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLView;

// The rendered report in its own window; reads data sources and loads subreports first, and reports what it couldn't read.
@interface RDLPreviewWindow : NSObject
- (instancetype)initWithContext:(RDLEditingContext *)context;
@property (nonatomic, readonly, strong) NSWindow *window;
@property (nonatomic, readonly, strong) RDLView *view;

- (void)show;
// Keeps the current page where it still exists.
- (void)refresh;

// Zero-based; out of range is clamped.
@property (nonatomic, readonly) NSUInteger pageCount;
@property (nonatomic, assign) NSUInteger pageIndex;
@property (nonatomic, readonly, copy) NSString *status;
// Empty when everything was found.
@property (nonatomic, readonly, copy) NSString *notes;

- (void)goToFirstPage:(id)sender;
- (void)goToPreviousPage:(id)sender;
- (void)goToNextPage:(id)sender;
- (void)goToLastPage:(id)sender;
- (void)printReport:(id)sender;
// Re-renders when the inputs panel is accepted, not when cancelled.
- (void)editInputs:(id)sender;
@property (nonatomic, readonly, copy) NSString *inputsSummary;
@end
