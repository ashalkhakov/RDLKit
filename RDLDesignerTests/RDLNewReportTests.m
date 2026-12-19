/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The new-report wizard's model and panel.
#import "RDLDesignerTestSupport.h"



@interface RDLNewReportTests : RDLDesignerTestCase
@end
@implementation RDLNewReportTests

- (void)testNewReport {

  {
    RDLNewReportOutcome *outcome = [RDLNewReport blankReport];
    if (outcome.report == nil || outcome.error)
      XCTFail(@"%@", @"a blank report should always be makeable");
    if (outcome.source != RDLNewReportSourceBlank)
      XCTFail(@"%@", @"a blank outcome should say so");
    if ([[outcome details] length])
      XCTFail(@"%@", @"a blank report has nothing to report");
    if ([[outcome summary] length] == 0)
      XCTFail(@"%@", @"every outcome needs a summary line");
    // A blank report is a body only, as in Report Builder.
    RDLReport *blank = outcome.report;
    if (blank.body.height <= 0)
      XCTFail(@"%@", @"a blank report has a body to put things in");
    if (blank.pageHeader.height != 0 || [blank.pageHeader.items count] ||
        blank.pageFooter.height != 0 || [blank.pageFooter.items count])
      XCTFail(@"a blank report has no head and no foot: %g high and %g high",
              blank.pageHeader.height, blank.pageFooter.height);
    NSString *xml = [RDLWriter XMLStringFromReport:blank];
    if ([xml rangeOfString:@"<PageHeader>"].location != NSNotFound ||
        [xml rangeOfString:@"<PageFooter>"].location != NSNotFound)
      XCTFail(@"%@", @"and neither is written to the file");
    blank.pageHeader.height = 0.5;
    if ([[RDLWriter XMLStringFromReport:blank] rangeOfString:@"<PageHeader>"].location == NSNotFound)
      XCTFail(@"%@", @"a head with a height is a head");
  }

  {
    NSURL *url = [NSURL fileURLWithPath:RDLDesignerFixture(@"invoice-two-column.docx")];
    RDLNewReportOutcome *outcome = [RDLNewReport reportFromWordDocumentAtURL:url];
    if (outcome.report == nil) {
      XCTFail(@"%@", [NSString stringWithFormat:@"the fixture should import: %@",
                                                 [outcome.error localizedDescription]]);
    } else {
      if (![outcome.report.name isEqualToString:@"invoice-two-column"])
        XCTFail(@"%@", [NSString stringWithFormat:@"the report takes the file's name: %@",
                                                   outcome.report.name]);
      if ([outcome.notes count] == 0)
        XCTFail(@"%@", @"an import has something to say about what it did");
      for (RDLDiagnostic *d in outcome.problems)
        if (d.severity == RDLDiagnosticSeverityError)
          XCTFail(@"%@", [NSString stringWithFormat:@"the scaffold should check clean: %@",
                                                     [d oneLineDescription]]);
      if ([[outcome summary] rangeOfString:@"field"].location == NSNotFound)
        XCTFail(@"%@", [NSString stringWithFormat:@"the summary should mention the fields "
                                                   @"to supply: '%@'",
                                                   [outcome summary]]);
      if ([[outcome details] length] == 0)
        XCTFail(@"%@", @"the notes should reach the details text");
    }
  }

  // Not a raise: the panel has to say what went wrong and stay open.
  {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"rdl-not-a-docx.docx"];
    [@"this is not a zip" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    RDLNewReportOutcome *outcome =
        [RDLNewReport reportFromWordDocumentAtURL:[NSURL fileURLWithPath:path]];
    if (outcome.report != nil)
      XCTFail(@"%@", @"a file that is not a .docx must not produce a report");
    if (outcome.error == nil)
      XCTFail(@"%@", @"a refused import must say why");
    if ([[outcome summary] rangeOfString:@"Could not read"].location == NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"the failure summary reads oddly: '%@'",
                                                 [outcome summary]]);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
  }

  {
    RDLNewReportOutcome *outcome = [RDLNewReport
        reportFromWordDocumentAtURL:[NSURL fileURLWithPath:@"/nowhere/absent.docx"]];
    if (outcome.report != nil || outcome.error == nil)
      XCTFail(@"%@", @"a missing file should come back as an error");
  }
}

- (void)testNewReportPanel {
  // The XIB is hand-written and ibtool silently drops markup it dislikes, so check outlets and actions.
  RDLNewReportPanel *panel = [[RDLNewReportPanel alloc] init];
  NSNib *nib = [[NSNib alloc]
      initWithNibNamed:@"RDLNewReportPanel"
                bundle:[NSBundle bundleForClass:[RDLNewReportPanel class]]];
  if (nib == nil || ![nib instantiateWithOwner:panel topLevelObjects:NULL]) {
    XCTFail(@"%@", @"RDLNewReportPanel.xib did not load");
    return;
  }

  // Read through KVC: the outlets are declared in the class extension.
  for (NSString *outlet in @[ @"window", @"blankCard", @"documentCard", @"fileLabel",
                              @"chooseButton", @"summaryLabel", @"detailsView",
                              @"detailsScroll", @"createButton", @"cancelButton" ]) {
    if ([panel valueForKey:outlet] == nil)
      XCTFail(@"%@", [NSString stringWithFormat:@"outlet %@ is not connected", outlet]);
  }

  NSMutableSet<NSString *> *actions = [NSMutableSet set];
  NSMutableArray<NSView *> *queue =
      [NSMutableArray arrayWithObject:[[panel valueForKey:@"window"] contentView]];
  while ([queue count]) {
    NSView *view = [queue lastObject];
    [queue removeLastObject];
    [queue addObjectsFromArray:[view subviews]];
    if (![view isKindOfClass:[NSButton class]])
      continue;
    NSButton *button = (NSButton *)view;
    if ([button action])
      [actions addObject:NSStringFromSelector([button action])];
    if ([button action] && [button target] != panel)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ does not target the panel",
                                                 NSStringFromSelector([button action])]);
  }
  for (NSString *action in @[ @"chooseBlank:", @"chooseDocument:", @"chooseFile:",
                              @"create:", @"cancel:" ]) {
    if (![actions containsObject:action])
      XCTFail(@"%@", [NSString stringWithFormat:@"no button sends %@", action]);
    if (![panel respondsToSelector:NSSelectorFromString(action)])
      XCTFail(@"%@", [NSString stringWithFormat:@"the panel does not implement %@", action]);
  }
}

@end
