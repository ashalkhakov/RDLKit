/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLReportDesigner.h"

@class RDLReport;

// A designer in its own window; with an NSDocument, subreports open through the document controller.
@interface RDLReportDesignerWindowController : NSWindowController <RDLReportDesignerDelegate, NSWindowDelegate>
- (instancetype)initWithDesigner:(RDLReportDesigner *)designer;
- (instancetype)initWithReport:(RDLReport *)report;
@property (nonatomic, readonly, strong) RDLReportDesigner *designer;

// Kept until the window closes.
+ (BOOL)showDesignerForURL:(NSURL *)url error:(NSError **)error;

// Centres it on screen when it doesn't fit beside this window.
- (void)placeBesideMe:(NSWindow *)other;
@end
