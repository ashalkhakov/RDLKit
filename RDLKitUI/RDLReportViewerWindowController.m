/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReportViewerWindowController.h"
#import "RDLKitUIBundle.h"
#import "RDLPane.h"
#import "RDLKit.h"
#import "RDLReportViewControllerInternal.h"

@interface RDLReportViewerWindowController ()
@property (nonatomic, readwrite, strong) RDLReportViewController *viewer;
@property (nonatomic, strong) IBOutlet NSView *viewerHost;
@end

@implementation RDLReportViewerWindowController

- (instancetype)initWithReport:(RDLReport *)report {
  return [self initWithViewer:[[RDLReportViewController alloc] initWithReport:report]];
}

- (instancetype)initWithViewer:(RDLReportViewController *)viewer {
  // By path: NSWindowController doesn't look in this library's bundle on every platform.
  NSString *nib = RDLKitUINibPath(@"RDLReportViewerWindow");
  if (nib == nil)
    return nil;
  self = [super initWithWindowNibPath:nib owner:self];
  if (self) {
    _viewer = viewer ?: [[RDLReportViewController alloc] init];
    [self window];
  }
  return self;
}

- (void)windowDidLoad {
  [super windowDidLoad];
  RDLFillHost(_viewerHost ?: [[self window] contentView], [_viewer view]);
  [_viewer viewFrameDidChange];
  NSString *name = _viewer.report.name;
  [[self window] setTitle:[name length] ? name : @"Report"];
}

@end
