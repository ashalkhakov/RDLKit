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

@implementation RDLReportDesigner (RDLElements)

#pragma mark - Subreports

- (NSURL *)URLForSubreport:(RDLSubreport *)subreport {
  // MS-RDL resolves subreports beside the report that names them.
  NSURL *base = [self.context.document baseURL];
  if (base == nil || [subreport.reportName length] == 0)
    return nil;
  RDLSubreportLoader *loader = [[RDLSubreportLoader alloc] initWithBaseURL:base];
  return [loader URLForReportName:subreport.reportName];
}

// Opened as its own document, beside this one, so master and detail are seen together.
- (void)editSubreport:(id)sender {
  (void)sender;
  RDLItem *item = [self.context selectedItem];
  if (![item isKindOfClass:[RDLSubreport class]])
    return;
  RDLSubreport *sub = (RDLSubreport *)item;
  if ([sub.reportName length] == 0) {
    [self complain:@"This subreport does not name a report yet"
              detail:@"Type the name of a report file beside this one — \"Crates\" for "
                     @"Crates.rdl — and try again."];
    return;
  }
  NSURL *url = [self URLForSubreport:sub];
  if (url == nil) {
    [self complain:@"Save this report first"
              detail:@"A subreport is named relative to the report that shows it, so this "
                     @"report needs a file of its own before the other one can be found."];
    return;
  }
  if (![[NSFileManager defaultManager] fileExistsAtPath:[url path]]) {
    // A sample's folder is inside the application, so a new subreport needs a saved report.
    if (self.context.document.fileURL == nil) {
      [self complain:@"Save this report first"
                detail:[NSString stringWithFormat:@"There is no report called \"%@\" beside this "
                                                  @"one yet, and this report has no file of its "
                                                  @"own to put one next to.", sub.reportName]];
      return;
    }
    if (![self offerToCreateSubreportAt:url named:sub.reportName])
      return;
  }
  [self openSubreportAtURL:url];
}

- (void)openSubreportAtURL:(NSURL *)url {
  id<RDLReportDesignerDelegate> delegate = self.delegate;
  if ([delegate respondsToSelector:@selector(reportDesigner:openSubreportAtURL:)] &&
      [delegate reportDesigner:self openSubreportAtURL:url])
    return;
  NSError *err = nil;
  if (![RDLReportDesignerWindowController showDesignerForURL:url error:&err])
    [self complain:@"Could not open the subreport" detail:err.localizedDescription ?: @""];
}

- (BOOL)offerToCreateSubreportAt:(NSURL *)url named:(NSString *)name {
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:[NSString stringWithFormat:@"There is no report called \"%@\" here yet",
                                                   name]];
  [alert setInformativeText:[NSString stringWithFormat:@"Create %@ beside this report?",
                                                       [url lastPathComponent]]];
  [alert addButtonWithTitle:@"Create"];
  [alert addButtonWithTitle:@"Cancel"];
  if ([alert runModal] != NSAlertFirstButtonReturn)
    return NO;
  RDLReport *blank = [RDLSamples blankReport];
  blank.name = [[url lastPathComponent] stringByDeletingPathExtension];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:blank];
  NSError *err = nil;
  if (![doc saveToURL:url error:&err]) {
    [self complain:@"Could not create the subreport" detail:err.localizedDescription ?: @""];
    return NO;
  }
  return YES;
}

- (void)complain:(NSString *)message detail:(NSString *)detail {
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:message];
  [alert setInformativeText:detail ?: @""];
  [alert runModal];
}

#pragma mark - Add / remove elements

- (void)addElement:(id)sender {
  (void)sender;
  NSArray *kinds = [self.context allowedElementKinds];
  if (![self loadAddElementPanel])
    return;
  [self.paletteCancelButton setTag:0];
  [self.paletteInfoLabel setStringValue:[NSString stringWithFormat:@"Insert %@",
                                                               [self.context insertionDescription]]];
  [self layOutAddElementPanelForKinds:kinds];
  [self.palettePanel center];
  NSInteger code = [NSApp runModalForWindow:self.palettePanel];
  [self.palettePanel orderOut:nil];
  // Kept, not released: freeing it while the modal session unwinds aborts in GNUstep's allocator.
  // The next -addElement: reloads the nib and the old panel goes then.
  if (code >= 1 && code <= (NSInteger)[kinds count])
    [self.context addItemOfKind:(RDLItemKind)[kinds[(NSUInteger)(code - 1)] integerValue]];
}

// Separate so checks can load the panel without the modal session.
- (BOOL)loadAddElementPanel {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLAddElementPanel"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:self topLevelObjects:NULL])
    return NO;
  RDLOwnWindow(self.palettePanel);
  return YES;
}

// Laid out in code: the caption and Cancel must move as the panel grows per kind. Public for checks.
- (void)layOutAddElementPanelForKinds:(NSArray<NSNumber *> *)kinds {
  const CGFloat margin = 12, captionHeight = 20, buttonHeight = 26, gap = 4, width = 260;
  NSUInteger count = [kinds count];
  CGFloat buttons = count ? count * buttonHeight + (count - 1) * gap : 0;
  CGFloat height = margin + captionHeight + gap + buttons + margin + buttonHeight + margin;
  [self.palettePanel setContentSize:NSMakeSize(width, height)];
  NSView *content = [self.palettePanel contentView];

  // A check may lay out the same panel twice.
  for (NSView *view in [[content subviews] copy])
    if (view != self.paletteInfoLabel && view != self.paletteCancelButton && view != self.paletteKindButtonPrototype)
      [view removeFromSuperview];

  [self.paletteInfoLabel setFrame:NSMakeRect(14, height - margin - captionHeight, width - 28,
                                         captionHeight)];
  [self.paletteCancelButton setFrame:NSMakeRect(14, margin, width - 28, buttonHeight)];

  CGFloat y = height - margin - captionHeight - gap - buttonHeight;
  NSInteger tag = 1;
  for (NSNumber *kind in kinds) {
    NSButton *b = RDLCopyOfPrototype(self.paletteKindButtonPrototype);
    [b setFrame:NSMakeRect(14, y, width - 28, buttonHeight)];
    [b setTitle:RDLTitleOfItemKind((RDLItemKind)[kind integerValue])];
    [b setTag:tag];
    [content addSubview:b];
    y -= buttonHeight + gap;
    tag += 1;
  }
}

- (void)paletteChoose:(NSButton *)sender {
  [NSApp stopModalWithCode:[sender tag]];
}

- (void)removeElement:(id)sender {
  (void)sender;
  [self.context deleteSelectedItem];
}

@end
