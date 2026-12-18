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

// The width each side pane opens at, set here rather than left to the frames
// in the XIB. GSXib5 lays the split's subviews out itself rather than
// restoring the frames Interface Builder recorded, which on GNUstep opened
// the inspector at about half the width its sections need; saying it in code
// is one answer that both platforms give the same.
- (void)setDefaultPaneWidths {
  CGFloat width = NSWidth([self.split bounds]);
  CGFloat divider = [self.split dividerThickness];
  // A window too narrow to give both sides their width keeps whatever the
  // split worked out: better a squeezed pane than a centre of nothing.
  if (width < kRDLLeftPaneWidth + kRDLRightPaneWidth + 2 * divider + kRDLSidePaneMinimum)
    return;
  [self.split setPosition:kRDLLeftPaneWidth ofDividerAtIndex:0];
  [self.split setPosition:width - kRDLRightPaneWidth - divider ofDividerAtIndex:1];
}

// What a wider window is for is a wider page, not a wider list of elements or
// a wider column of inspector fields: both side panes hold controls that are
// laid out at their own width and would only gather empty space. So the
// window's growth goes to the centre, and the sides keep whatever width they
// were dragged to -- which is what Report Builder, Xcode and Interface Builder
// all do with their side panes.
- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)subview {
  NSArray<NSView *> *panes = [splitView subviews];
  // In the centre, a taller window is for more page: the groups pane keeps the
  // height it was dragged to and the canvas takes the rest.
  if (splitView == self.centerSplit)
    return subview != [panes lastObject];
  // Once there is not enough width for all three, holding the sides at their
  // size means the centre absorbs the whole shortfall and collapses to
  // nothing. Below that everyone gives way together, so a window that is too
  // small is merely cramped rather than missing a pane.
  if (NSWidth([splitView bounds]) < RDLReportDesignerMinimumSize().width)
    return YES;
  return subview != [panes firstObject] && subview != [panes lastObject];
}

#if !defined(__APPLE__)
// GNUstep's -adjustSubviews always sizes the last subview to whatever space is
// left and never asks -shouldAdjustSizeOfSubview: about it, so a trailing side
// pane (the inspector) cannot hold its width there. Distribute by hand to the
// same rule the method above states: keep the subviews that should not adjust
// at their current span, and share what is left among those that should, in
// proportion to the spans they had.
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

// A pane dragged down to nothing is a pane nobody can get back without knowing
// the divider is still there, so each side has a floor. They are the widths
// the XIB opens at, less what a pane can lose and still read.
- (CGFloat)splitView:(NSSplitView *)splitView
    constrainMinCoordinate:(CGFloat)proposed
               ofSubviewAt:(NSInteger)index {
  // The canvas keeps a page's worth of room; dragging the divider further than
  // that collapses the groups pane rather than squeezing the page away.
  if (splitView == self.centerSplit)
    return MAX(proposed, kRDLCanvasMinimumHeight);
  return index == 0 ? MAX(proposed, kRDLSidePaneMinimum) : proposed;
}

// The groups pane is the one thing here that collapses: it is about the region
// being worked in, and a report with no tablix in it has no use for the space.
// Dragging it shut, double-clicking the divider and the View menu item are
// three ways to the same state.
- (BOOL)splitView:(NSSplitView *)splitView canCollapseSubview:(NSView *)subview {
  return splitView == self.centerSplit && subview == [[splitView subviews] lastObject];
}

- (BOOL)splitView:(NSSplitView *)splitView
    shouldCollapseSubview:(NSView *)subview
    forDoubleClickOnDividerAtIndex:(NSInteger)index {
  RDL_UNUSED(index);
  return [self splitView:splitView canCollapseSubview:subview];
}

// Whether the groups pane is showing, and the two ways it changes.
- (BOOL)groupsPaneIsShowing {
  if (_hosted)
    return [self.groupsHost window] != nil;
  return self.centerSplit != nil && ![self.centerSplit isSubviewCollapsed:self.groupsHost];
}

// How tall the groups pane may be here: what is asked for, less whatever the
// canvas needs to keep. A window too short for both gives the canvas its floor
// and the pane what is left.
- (CGFloat)groupsPaneHeightFitting:(CGFloat)wanted {
  if (wanted <= 0)
    return 0;
  CGFloat room = NSHeight([self.centerSplit bounds]) - kRDLCanvasMinimumHeight - [self.centerSplit dividerThickness];
  // A pane shorter than it needs is a pane with its buttons cut off, which is
  // worse than a canvas shorter than it likes: a window with no room for both
  // gives the pane what it needs and the canvas the rest. Shutting it is the
  // way to give the canvas the window back.
  return MAX(kRDLGroupsPaneMinimum, MIN(wanted, room));
}

// Where the divider goes for a pane of that height. Which way the split counts
// from is AppKit's business and has not been the same on every machine this
// runs on, so the height is measured afterwards and the divider corrected by
// what it came out wrong by, rather than the arithmetic being trusted once.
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
    // A pass that shut the pane went too far: the one before it stands.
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
    // Remembered, so it comes back the size it was rather than the size the
    // XIB opened at -- and not a height it was only squeezed to by a window
    // too short to hold it.
    // A height the window squeezed it to is the window's, not a choice, so it
    // is not remembered: a pane shut in a short window and opened in a tall one
    // comes back the size it was last given room for.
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
  // Hosted, the groups are the host's pane: asked for, they are brought
  // forward there, and the host's own control puts them away.
  if (_hosted) {
    id<RDLReportDesignerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(reportDesigner:showPart:)])
      [delegate reportDesigner:self showPart:_groupsController];
    return;
  }
  [self showGroupsPane:![self groupsPaneIsShowing]];
}

- (CGFloat)splitView:(NSSplitView *)splitView
    constrainMaxCoordinate:(CGFloat)proposed
               ofSubviewAt:(NSInteger)index {
  // The centre split stacks the canvas over the groups pane, so what is left
  // to the divider is measured down the window, not across it. This used to
  // answer for it with the side panes' rule -- a width -- which capped the
  // divider at the canvas's own width and left the pane as tall as the window
  // was narrow.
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
