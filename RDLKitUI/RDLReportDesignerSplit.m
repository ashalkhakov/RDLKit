/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReportDesigner.h"
#import "RDLReportDesignerInternal.h"
#import "RDLKitUIBundle.h"
#import "RDLChange.h"
#import "RDLSelection.h"
#import "RDLPreviewWindow.h"
#import "RDLGroupsView.h"
#import "RDLSourceView.h"
#import "RDLCanvasView.h"
#import "RDLEditingContext.h"
#import "RDLInspectorView.h"
#import "RDLDataView.h"
#import "RDLExpressionHelper.h"
#import "RDLOutlineDataSource.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLSamples.h"
#import "RDLCompatibility.h"
#import "RDLTabBadge.h"
#import "RDLDatasetNavigator.h"
#import "RDLDataSourceNavigator.h"
#import "RDLParameterInspectorView.h"
#import "RDLProblemsView.h"
#import "RDLParameterNavigator.h"
#import "RDLDataSourceView.h"
#import "RDLDatasetFieldsView.h"
#import "RDLInsertPalette.h"
#import "RDLPane.h"
#import "RDLFieldInspectorView.h"
#import "RDLPageGeometry.h"
#import "ThirdParty/DMTabBar/DMTabBar.h"
#import "ThirdParty/DMTabBar/DMTabBarItem.h"
#import <objc/runtime.h>
#import "RDLReportDesignerParts.h"

// The delegate methods the class says it answers are answered here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLReportDesigner (RDLSplit)

#pragma mark - The split

// Set in code: GSXib5 lays out split subviews itself, opening the inspector at half the width it needs.
- (void)setDefaultPaneWidths {
  CGFloat width = NSWidth([self.split bounds]);
  CGFloat divider = [self.split dividerThickness];
  // Too narrow for both: keep what the split worked out rather than collapse the centre.
  if (width < kRDLLeftPaneWidth + kRDLRightPaneWidth + 2 * divider + kRDLSidePaneMinimum)
    return;
  [self.split setPosition:kRDLLeftPaneWidth ofDividerAtIndex:0];
  [self.split setPosition:width - kRDLRightPaneWidth - divider ofDividerAtIndex:1];
}

// Growth goes to the centre; side panes keep their dragged width, as in Report Builder and Xcode.
- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)subview {
  NSArray<NSView *> *panes = [splitView subviews];
  if (splitView == self.centerSplit)
    return subview != [panes lastObject];
  // Below the minimum, all panes shrink together so the centre doesn't collapse to nothing.
  if (NSWidth([splitView bounds]) < RDLReportDesignerMinimumSize().width)
    return YES;
  return subview != [panes firstObject] && subview != [panes lastObject];
}

#if !defined(__APPLE__)
// GNUstep's -adjustSubviews always sizes the last subview to the leftover space without asking
// -shouldAdjustSizeOfSubview:, so the inspector couldn't hold its width. Distribute by hand by that rule.
- (void)splitView:(NSSplitView *)splitView resizeSubviewsWithOldSize:(NSSize)oldSize {
  RDL_UNUSED(oldSize);
  NSArray<NSView *> *subs = [splitView subviews];
  NSUInteger n = [subs count];
  if (n == 0)
    return;
  BOOL vertical = [splitView isVertical];
  NSRect bounds = [splitView bounds];
  CGFloat divider = [splitView dividerThickness];
  CGFloat total = (vertical ? NSWidth(bounds) : NSHeight(bounds)) - divider * (CGFloat)(n - 1);
  CGFloat spans[n];
  BOOL adjust[n];
  CGFloat oldAdjustable = 0, fixed = 0;
  NSUInteger adjustableCount = 0;
  for (NSUInteger i = 0; i < n; i++) {
    NSRect f = [subs[i] frame];
    spans[i] = vertical ? NSWidth(f) : NSHeight(f);
    adjust[i] = ![splitView isSubviewCollapsed:subs[i]] &&
                [self splitView:splitView shouldAdjustSizeOfSubview:subs[i]];
    if (adjust[i]) {
      oldAdjustable += spans[i];
      adjustableCount++;
    } else {
      fixed += spans[i];
    }
  }
  CGFloat forAdjustable = MAX(0, total - fixed);
  CGFloat running = 0;
  for (NSUInteger i = 0; i < n; i++) {
    CGFloat span = spans[i];
    if (adjust[i])
      span = oldAdjustable > 0.5 ? forAdjustable * (spans[i] / oldAdjustable)
                                 : forAdjustable / (CGFloat)adjustableCount;
    NSRect r = vertical ? NSMakeRect(running, 0, span, NSHeight(bounds))
                        : NSMakeRect(0, running, NSWidth(bounds), span);
    [subs[i] setFrame:[splitView centerScanRect:r]];
    running += span + divider;
  }
}
#endif

// A floor per side, so a pane can't be dragged to nothing and lost.
- (CGFloat)splitView:(NSSplitView *)splitView
    constrainMinCoordinate:(CGFloat)proposed
               ofSubviewAt:(NSInteger)index {
  // Past the canvas's minimum, the groups pane collapses rather than squeezing the page.
  if (splitView == self.centerSplit)
    return MAX(proposed, kRDLCanvasMinimumHeight);
  return index == 0 ? MAX(proposed, kRDLSidePaneMinimum) : proposed;
}

- (BOOL)splitView:(NSSplitView *)splitView canCollapseSubview:(NSView *)subview {
  return splitView == self.centerSplit && subview == [[splitView subviews] lastObject];
}

- (BOOL)splitView:(NSSplitView *)splitView
    shouldCollapseSubview:(NSView *)subview
    forDoubleClickOnDividerAtIndex:(NSInteger)index {
  RDL_UNUSED(index);
  return [self splitView:splitView canCollapseSubview:subview];
}

- (BOOL)groupsPaneIsShowing {
  if (_hosted)
    return [self.groupsHost window] != nil;
  return self.centerSplit != nil && ![self.centerSplit isSubviewCollapsed:self.groupsHost];
}

- (CGFloat)groupsPaneHeightFitting:(CGFloat)wanted {
  if (wanted <= 0)
    return 0;
  CGFloat room = NSHeight([self.centerSplit bounds]) - kRDLCanvasMinimumHeight - [self.centerSplit dividerThickness];
  // Buttons cut off are worse than a short canvas.
  return MAX(kRDLGroupsPaneMinimum, MIN(wanted, room));
}

// Split orientation has differed across platforms, so the result is measured and the divider corrected.
- (void)setGroupsPaneHeight:(CGFloat)wanted {
  CGFloat target = [self groupsPaneHeightFitting:wanted];
  CGFloat position = NSHeight([self.centerSplit bounds]) - target - [self.centerSplit dividerThickness];
  CGFloat lastGood = position;
  for (NSUInteger pass = 0; pass < 3; pass++) {
    [self.centerSplit setPosition:position ofDividerAtIndex:0];
    CGFloat got = [self.centerSplit isSubviewCollapsed:self.groupsHost] ? 0 : NSHeight([self.groupsHost frame]);
    CGFloat wrongBy = got - target;
    if (fabs(wrongBy) < 0.5)
      return;
    if (got <= 0) {
      [self.centerSplit setPosition:lastGood ofDividerAtIndex:0];
      return;
    }
    lastGood = position;
    position += wrongBy;
  }
}

- (void)showGroupsPane:(BOOL)show {
  if (self.centerSplit == nil || show == [self groupsPaneIsShowing])
    return;
  if (!show) {
    // A height the window only squeezed it to is not remembered.
    CGFloat height = NSHeight([self.groupsHost frame]);
    CGFloat room = NSHeight([self.centerSplit bounds]) - kRDLCanvasMinimumHeight - [self.centerSplit dividerThickness];
    if (height > kRDLGroupsPaneMinimum && height < room - 0.5)
      _groupsPaneHeight = height;
    [self.centerSplit setPosition:NSHeight([self.centerSplit bounds]) ofDividerAtIndex:0];
    return;
  }
  [self setGroupsPaneHeight:_groupsPaneHeight > kRDLGroupsPaneMinimum ? _groupsPaneHeight
                                                                     : kRDLGroupsPaneHeight];
}

- (void)toggleGroupsPane:(id)sender {
  RDL_UNUSED(sender);
  // Hosted, the groups are the host's pane.
  if (_hosted) {
    id<RDLReportDesignerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(reportDesigner:showPart:)])
      [delegate reportDesigner:self showPart:_groupsController];
    return;
  }
  [self showGroupsPane:![self groupsPaneIsShowing]];
}

#pragma mark - The Parameters pane

- (BOOL)parametersPaneIsShowing {
  return self.parameterPane != nil && !_hidesParametersPane;
}

- (void)fitParametersPane {
  NSView *area = self.canvasArea, *host = self.parameterPaneHost;
  if (area == nil || host == nil)
    return;
  [self.parameterPane reload];
  BOOL showing = [self parametersPaneIsShowing];
  CGFloat height = showing ? MIN([self.parameterPane fittingHeight], kRDLParametersPaneMaximum) : 0;
  NSRect bounds = [area bounds];
  [host setHidden:!showing];
  [host setFrame:NSMakeRect(0, NSMaxY(bounds) - height, NSWidth(bounds), height)];
  [self.canvasScroll setFrame:NSMakeRect(0, 0, NSWidth(bounds), NSHeight(bounds) - height)];
}

- (void)toggleParametersPane:(id)sender {
  RDL_UNUSED(sender);
  _hidesParametersPane = !_hidesParametersPane;
  [self fitParametersPane];
}

- (CGFloat)splitView:(NSSplitView *)splitView
    constrainMaxCoordinate:(CGFloat)proposed
               ofSubviewAt:(NSInteger)index {
  // The centre split is vertical: measure down, not across.
  if (splitView == self.centerSplit)
    return MIN(proposed, NSHeight([splitView bounds]) - kRDLGroupsPaneMinimum -
                             [splitView dividerThickness]);
  NSArray<NSView *> *panes = [splitView subviews];
  if (index != (NSInteger)[panes count] - 2)
    return proposed;
  return MIN(proposed, NSWidth([splitView bounds]) - kRDLSidePaneMinimum -
                           [splitView dividerThickness]);
}

@end
