/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDesignerTestSupport.h"
#import "RDLDataSourceNavigator.h"
#import "DMTabBar.h"
#import "DMTabBarItem.h"
#import "RDLToolbarIcons.h"
#import "RDLDesignerWindow.h"
#import "RDLSourceView.h"
#import "RDLDatasetNavigator.h"
#import "RDLDatasetFieldsView.h"

// Each of these passed on macOS while being wrong on GNUstep.
@interface RDLPortabilityTests : RDLDesignerTestCase
@end

static NSArray<NSString *> *RDLSourceXIBPaths(void) {
  NSString *root = [[@(__FILE__) stringByDeletingLastPathComponent] stringByDeletingLastPathComponent];
  NSMutableArray<NSString *> *paths = [NSMutableArray array];
  for (NSString *folder in @[ @"RDLDesigner", @"RDLKitUI" ]) {
    NSString *dir = [root stringByAppendingPathComponent:folder];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL])
      if ([[name pathExtension] isEqualToString:@"xib"])
        [paths addObject:[dir stringByAppendingPathComponent:name]];
  }
  return paths;
}

@implementation RDLPortabilityTests

// An NSButton with no title is called "Button" on GNUstep, so every icon-only tab read "Butt".
- (void)testATabShowsItsIconAndNothingElse {
  DMTabBarItem *item = [DMTabBarItem tabBarItemWithIcon:RDLToolbarIcon(RDLToolbarGlyphAdd) tag:1];
  NSButton *button = [item valueForKey:@"tabBarItemButton"];
  if (button == nil) {
    XCTFail(@"%@", @"a tab item has no button");
    return;
  }
  if ([[button title] length] != 0)
    XCTFail(@"%@", [NSString stringWithFormat:@"a tab carries the title '%@'", [button title]]);
  if ([button imagePosition] != NSImageOnly)
    XCTFail(@"%@", @"a tab would draw a title if it had one");
}

// A letter is a title the platform draws and can decline to; a drawn glyph is the same everywhere.
- (void)testToolbarIconsAreDrawn {
  for (RDLToolbarGlyph glyph = RDLToolbarGlyphBold; glyph <= RDLToolbarGlyphMoveRight; glyph++) {
    NSImage *icon = RDLToolbarIcon(glyph);
    if (icon == nil || NSEqualSizes([icon size], NSZeroSize))
      XCTFail(@"%@", [NSString stringWithFormat:@"glyph %ld drew nothing", (long)glyph]);
  }
  // A button asks for its icon whenever it draws.
  if (RDLToolbarIcon(RDLToolbarGlyphBold) != RDLToolbarIcon(RDLToolbarGlyphBold))
    XCTFail(@"%@", @"the icons are redrawn rather than kept");
}

// GNUstep's XIB reader skips names it does not know and carries on: labelColor leaves no colour, a meta font no size.
- (void)testXIBsStayInTheVocabularyBothPlatformsRead {
  NSMutableArray<NSString *> *paths = [NSMutableArray array];
  // On macOS the bundle holds compiled XIBs, so read the source tree; GNUstep keeps them as they are in the bundle.
  [paths addObjectsFromArray:RDLSourceXIBPaths()];
  [paths addObjectsFromArray:[[NSBundle bundleForClass:[self class]] pathsForResourcesOfType:@"xib"
                                                                                inDirectory:nil]];
  if ([paths count] == 0)
    return;  // neither copy is readable here; the other platform's run has them

  for (NSString *path in paths) {
    NSString *xml = [NSString stringWithContentsOfFile:path
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];
    NSString *file = [path lastPathComponent];
    for (NSString *colour in @[ @"labelColor", @"secondaryLabelColor" ])
      if ([xml rangeOfString:colour].location != NSNotFound)
        XCTFail(@"%@", [NSString stringWithFormat:@"%@ names %@, which is not in GNUstep's "
                                                  @"System colour list", file, colour]);
    // Sized meta fonts are fine: the size is in the file.
    if ([xml rangeOfString:@"metaFont=\"user\"/>"].location != NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ has a user font with no size, which "
                                                @"GNUstep cannot size", file]);
  }
}

// GNUstep's default text colours are not Cocoa's: the source pane came out black on black.
- (void)testEveryTextViewSaysWhatItDrawsIn {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLReport emptyReportNamed:@"Read"]];
  RDLSourceView *source = [[RDLSourceView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400)
                                                       context:ctx];
  NSTextView *text = [source valueForKey:@"text"];
  if (text == nil) {
    XCTFail(@"%@", @"the source pane should have its text view");
    return;
  }
  if (![text drawsBackground])
    XCTFail(@"%@", @"a pane that draws no background of its own takes whatever is behind it");
  NSColor *ink = [[text textColor] colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSColor *paper = [[text backgroundColor] colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (ink == nil || paper == nil) {
    XCTFail(@"%@", @"the text view should say both its colours");
    return;
  }
  CGFloat difference = fabs([ink redComponent] - [paper redComponent]) +
                       fabs([ink greenComponent] - [paper greenComponent]) +
                       fabs([ink blueComponent] - [paper blueComponent]);
  if (difference < 0.3)
    XCTFail(@"the text and its ground are the same colour: %@ on %@", ink, paper);
}

// On GNUstep the first click starts editing, so an editable column that goes nowhere swallows the row's click.
- (void)testNoTableOffersAnEditNobodyTakes {
  NSArray<NSString *> *xibs = RDLSourceXIBPaths();
  if ([xibs count] == 0)
    return;  // the source tree is not readable here; the other platform's run has it
  NSUInteger looked = 0;
  for (NSString *path in xibs) {
    NSString *name = [path lastPathComponent];
    NSString *xml = [NSString stringWithContentsOfFile:path
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];
    if (xml == nil)
      continue;
    // A text field of its own is a different thing and is editable on purpose.
    NSRange editable = [xml rangeOfString:@"key=\"dataCell\""];
    BOOL offers = NO;
    while (editable.location != NSNotFound) {
      NSUInteger end = NSMaxRange(editable);
      NSRange rest = NSMakeRange(end, MIN((NSUInteger)200, [xml length] - end));
      NSRange stop = [xml rangeOfString:@">" options:0 range:rest];
      NSRange cell = NSMakeRange(editable.location,
                                 (stop.location == NSNotFound ? NSMaxRange(rest) : stop.location) -
                                     editable.location);
      if ([xml rangeOfString:@"editable=\"YES\"" options:0 range:cell].location != NSNotFound)
        offers = YES;
      NSRange after = NSMakeRange(end, [xml length] - end);
      editable = [xml rangeOfString:@"key=\"dataCell\"" options:0 range:after];
    }
    if (!offers)
      continue;
    looked += 1;
    NSRange ownerClass = [xml rangeOfString:@"userLabel=\"File's Owner\" customClass=\""];
    if (ownerClass.location == NSNotFound)
      continue;
    NSUInteger from = NSMaxRange(ownerClass);
    NSRange quote = [xml rangeOfString:@"\"" options:0 range:NSMakeRange(from, [xml length] - from)];
    NSString *owner = [xml substringWithRange:NSMakeRange(from, quote.location - from)];
    Class cls = NSClassFromString(owner);
    if (cls == Nil)
      continue;
    if (![cls instancesRespondToSelector:@selector(tableView:setObjectValue:forTableColumn:row:)] &&
        ![cls instancesRespondToSelector:@selector(outlineView:setObjectValue:forTableColumn:byItem:)])
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ offers an editable column and %@ takes no "
                                                @"edit from it", name, owner]);
  }
  if (looked == 0)
    XCTFail(@"%@", @"nothing was looked at, so this checks nothing");
}

// The GNUstep build stops at the first file using Cocoa-only API; each entry here once broke it.
- (void)testTheSourcesStayInTheAPIBothPlatformsHave {
  NSString *root = [[@(__FILE__) stringByDeletingLastPathComponent] stringByDeletingLastPathComponent];
  NSArray<NSArray<NSString *> *> *banned = @[
    @[ @"NSPrintInfoAttributeKey", @"spell the key type NSString *; GNUstep has no such typedef" ],
    @[ @"layoutSubtreeIfNeeded", @"Auto Layout; this designer lays out with springs and struts" ],
    @[ @"layoutIfNeeded", @"Auto Layout; ask the window to display instead" ],
  ];
  // Allowed behind a -respondsToSelector: check, since the feature does not exist on the other platform.
  NSArray<NSString *> *guarded = @[ @"setAutomaticQuoteSubstitutionEnabled:" ];

  NSFileManager *fm = [NSFileManager defaultManager];
  for (NSString *folder in @[ @"RDLDesigner", @"RDLKitUI", @"RDLDesignerTests", @"RDLKit", @"RDLKit/MiniVB" ]) {
    NSString *dir = [root stringByAppendingPathComponent:folder];
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL]) {
      if (![@[ @"m", @"h" ] containsObject:[name pathExtension]])
        continue;
      // This file names every one of them, which is not a use of any.
      if ([name isEqualToString:[@(__FILE__) lastPathComponent]])
        continue;
      NSString *path = [dir stringByAppendingPathComponent:name];
      NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
      if (text == nil)
        continue;
      NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
      for (NSUInteger i = 0; i < [lines count]; i++) {
        NSString *line = lines[i];
        NSString *code = [[line componentsSeparatedByString:@"//"] firstObject] ?: @"";
        for (NSArray<NSString *> *entry in banned)
          if ([code rangeOfString:entry[0]].location != NSNotFound)
            XCTFail(@"%@:%lu uses %@ — %@", name, (unsigned long)i + 1, entry[0], entry[1]);
        for (NSString *call in guarded) {
          if ([code rangeOfString:call].location == NSNotFound)
            continue;
          NSString *before = i > 0 ? lines[i - 1] : @"";
          if ([code rangeOfString:@"respondsToSelector"].location == NSNotFound &&
              [before rangeOfString:@"respondsToSelector"].location == NSNotFound)
            XCTFail(@"%@:%lu calls %@ without asking whether it is there", name,
                    (unsigned long)i + 1, call);
        }
      }
    }
  }
}

// On GNUstep this sequence aborted with "corrupted double-linked list"; run under a hardened allocator on both platforms.
- (void)testAddingADatasetThenFieldsThenATablix {
  RDLReport *report = [RDLReport emptyReportNamed:@"Fresh"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }

  // A fresh report cannot have datasets until it has a data source.
  RDLDataSourceNavigator *sources = [wc valueForKey:@"dataSourceNavigator"];
  [sources addDataSource:nil];
  if ([report.dataSources count] == 0) {
    XCTFail(@"%@", @"the + added no data source");
    return;
  }

  RDLDatasetNavigator *nav = [wc valueForKey:@"datasetNavigator"];
  [nav addDataSet:nil];
  RDLDataSet *ds = [report.dataSets lastObject];
  if (ds == nil) {
    XCTFail(@"%@", @"the + added no dataset");
    return;
  }
  [wc datasetNavigator:nav didSelectDataSet:ds];

  RDLDatasetFieldsView *fields = [wc valueForKey:@"datasetFields"];
  [fields addField:nil];
  [fields addField:nil];
  if ([[ds fields] count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"the dataset has %lu fields, not two",
                                              (unsigned long)[[ds fields] count]]);

  [ctx.selection selectBandWithKey:@"body"];
  [ctx addItemOfKind:RDLItemKindTablix];
  RDLTablix *tablix = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)it;
  if (tablix == nil) {
    XCTFail(@"%@", @"no tablix was inserted");
    return;
  }
  // A tablix scaffolded onto nothing is how a zero width gets made.
  if (![tablix.dataSetName isEqualToString:ds.name])
    XCTFail(@"%@", [NSString stringWithFormat:@"the tablix names %@ and the dataset is %@",
                                              tablix.dataSetName, ds.name]);
  if ([tablix.columnSpecs count] != 2 || [tablix.tablixBody.rows count] == 0)
    XCTFail(@"%@", @"the tablix was not scaffolded onto the dataset");
  if (!(tablix.width > 0) || !(tablix.height > 0))
    XCTFail(@"%@", [NSString stringWithFormat:@"the tablix is %g by %g", tablix.width,
                                              tablix.height]);

  // Onto a dataset nothing has ever put a row in: the other reported crash.
  [ctx.selection selectBandWithKey:@"body"];
  [ctx addItemOfKind:RDLItemKindTextbox];
  RDLTextbox *box = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTextbox class]])
      box = (RDLTextbox *)it;
  if (box == nil)
    XCTFail(@"%@", @"no textbox was inserted");

  // A dataset with fields and no rows, which a report never has on disk.
  NSArray *pages = [RDLGenerator pagesForReport:report parameters:@{}];
  for (RDLLaidOutPage *p in pages)
    for (RDLLaidOutItem *it in p.items)
      // Both come out of dividing by a width nothing set, and reach the drawing code as a size to allocate.
      if (!(it.w >= 0) || !(it.h >= 0) || !(it.x == it.x) || !(it.y == it.y))
        XCTFail(@"%@", [NSString stringWithFormat:@"%@ is laid out at %g,%g %g by %g", it.name,
                                                  it.x, it.y, it.w, it.h]);
}

// Cocoa forgives the extra release; GNUstep aborts in the allocator, somewhere else entirely.
- (void)testXIBWindowsDoNotReleaseThemselves {
  NSUInteger windows = 0;
  for (NSString *path in RDLSourceXIBPaths()) {
    NSString *name = [path lastPathComponent];
    NSString *xml = [NSString stringWithContentsOfFile:path
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];
    NSRange at = [xml rangeOfString:@"<window "];
    while (at.location != NSNotFound) {
      NSRange rest = NSMakeRange(NSMaxRange(at), [xml length] - NSMaxRange(at));
      NSRange close = [xml rangeOfString:@">" options:0 range:rest];
      NSString *tag = [xml substringWithRange:NSMakeRange(at.location,
                                                          NSMaxRange(close) - at.location)];
      windows++;
      if ([tag rangeOfString:@"releasedWhenClosed=\"NO\""].location == NSNotFound)
        XCTFail(@"%@", [NSString stringWithFormat:@"the window in %@ releases itself when it "
                                                  @"closes, and its controller releases it too",
                                                  name]);
      rest = NSMakeRange(NSMaxRange(close), [xml length] - NSMaxRange(close));
      at = [xml rangeOfString:@"<window " options:0 range:rest];
    }
  }
  if (windows == 0 && [RDLSourceXIBPaths() count])
    XCTFail(@"%@", @"no windows were found to check");
}

// Plist and makefile lines nothing else exercises.
- (void)testTheAppIsPackagedWithAnIconAndAVersion {
  NSString *dir = [RDLSourceDirectory() stringByDeletingLastPathComponent];
  NSString *(^read)(NSString *) = ^NSString *(NSString *relative) {
    return [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:relative]
                                     encoding:NSUTF8StringEncoding
                                        error:NULL];
  };
  // gnustep-make generates Info-gnustep.plist from <App>-Info.plist, so one plist serves both platforms.
  NSString *plist = read(@"RDLDesigner/RDLDesigner-Info.plist");
  NSString *makefile = read(@"RDLDesigner/GNUmakefile");
  NSString *project = read(@"RDLKit.xcodeproj/project.pbxproj");
  if (plist == nil || makefile == nil || project == nil) {
    XCTFail(@"%@", @"could not read the packaging files");
    return;
  }

  if ([makefile rangeOfString:@"RDLDesigner_APPLICATION_ICON = RDLDesigner.png"].location ==
      NSNotFound)
    XCTFail(@"%@", @"the GNUstep build should name the application icon");
  if ([makefile rangeOfString:@"\n  RDLDesigner.png"].location == NSNotFound)
    XCTFail(@"%@", @"and install it as a resource, or there is nothing to show");
  if ([plist rangeOfString:@"CFBundleIconFile"].location == NSNotFound)
    XCTFail(@"%@", @"the Cocoa bundle should name its icon file");
  for (NSString *icon in @[ @"RDLDesigner/RDLDesigner.png", @"RDLDesigner/RDLDesigner.icns" ])
    if (![[NSFileManager defaultManager]
            fileExistsAtPath:[dir stringByAppendingPathComponent:icon]])
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is missing", icon]);
  // The test bundle is not the app, so the project file is what can be checked.
  if ([project rangeOfString:@"RDLDesigner.icns"].location == NSNotFound)
    XCTFail(@"%@", @"the Xcode project should build the icon into the app");

  // GSInfoPanel reads exactly these keys; Cocoa reads NSHumanReadableCopyright, generated by the project.
  for (NSString *key in @[ @"Authors", @"Copyright", @"CopyrightDescription", @"URL" ])
    if ([plist rangeOfString:key].location == NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"the About panel needs %@ in "
                                                @"RDLDesigner-Info.plist", key]);
  if ([plist rangeOfString:@"LGPL"].location == NSNotFound)
    XCTFail(@"%@", @"CopyrightDescription should name the licence");
  if ([project rangeOfString:@"INFOPLIST_KEY_NSHumanReadableCopyright = \"\";"].location !=
      NSNotFound)
    XCTFail(@"%@", @"the Cocoa bundle should carry a copyright line too");

  // Written by gnustep-release-actions' stamp-version.sh.
  NSString *release = nil;
  NSTextCheckingResult *match = [[NSRegularExpression
      regularExpressionWithPattern:@"<key>ApplicationRelease</key>\\s*<string>([^<]+)</string>"
                           options:0
                             error:NULL] firstMatchInString:plist
                                                    options:0
                                                      range:NSMakeRange(0, [plist length])];
  if (match)
    release = [plist substringWithRange:[match rangeAtIndex:1]];
  if ([release length] == 0) {
    XCTFail(@"%@", @"the plist should carry an ApplicationRelease");
    return;
  }
  if ([plist rangeOfString:[NSString stringWithFormat:@"<key>FullVersionID</key>\n  <string>%@</string>",
                                                             release]].location == NSNotFound)
    XCTFail(@"%@", @"FullVersionID should say the same as ApplicationRelease");
  // CURRENT_PROJECT_VERSION is compiled as a double, and CFBundleShortVersionString is integers and periods only.
  NSString *numeric = release;
  NSCharacterSet *digitsAndDots =
      [NSCharacterSet characterSetWithCharactersInString:@"0123456789."];
  NSRange notNumeric = [release rangeOfCharacterFromSet:[digitsAndDots invertedSet]];
  if (notNumeric.location != NSNotFound)
    numeric = [release substringToIndex:notNumeric.location];
  while ([numeric hasSuffix:@"."])
    numeric = [numeric substringToIndex:[numeric length] - 1];
  if ([numeric length] == 0)
    numeric = @"0.0.0";
  if ([plist rangeOfString:@"<key>CFBundleShortVersionString</key>\n  <string>$(MARKETING_VERSION)</string>"]
          .location == NSNotFound)
    XCTFail(@"%@", @"CFBundleShortVersionString should be $(MARKETING_VERSION)");
  // gnustep-make generates a file of that name, so one in the source directory silently disagrees with what ships.
  if ([[NSFileManager defaultManager]
          fileExistsAtPath:[dir stringByAppendingPathComponent:
                                    @"RDLDesigner/Info-gnustep.plist"]])
    XCTFail(@"%@", @"RDLDesigner/Info-gnustep.plist is not read by anything -- "
                   @"gnustep-make generates that file from RDLDesigner-Info.plist");
  // Xcode generates the bundle's plist from these.
  if ([project rangeOfString:[NSString stringWithFormat:@"MARKETING_VERSION = %@;", numeric]].location ==
      NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"MARKETING_VERSION should be %@", numeric]);
  // CFBundleVersion is what Sparkle compares, and is compiled as a number.
  NSString *(^valueOf)(NSString *, NSString *) = ^NSString *(NSString *text, NSString *pattern) {
    NSTextCheckingResult *found = [[NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL]
        firstMatchInString:text options:0 range:NSMakeRange(0, [text length])];
    return found ? [text substringWithRange:[found rangeAtIndex:1]] : nil;
  };
  NSString *build = valueOf(project, @"CURRENT_PROJECT_VERSION = ([^;]*);");
  NSString *bundleVersion = valueOf(plist, @"<key>CFBundleVersion</key>\\s*<string>([^<]*)</string>");
  if ([build length] == 0 || [build rangeOfCharacterFromSet:[digitsAndDots invertedSet]].location != NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"CURRENT_PROJECT_VERSION should be a number, not %@", build]);
  if (![bundleVersion isEqualToString:@"$(CURRENT_PROJECT_VERSION)"])
    XCTFail(@"%@", [NSString stringWithFormat:@"CFBundleVersion should be $(CURRENT_PROJECT_VERSION), not %@",
                                              bundleVersion]);
}

// Report Builder refuses the 2010 namespace with the 2008 shape (Body, Width and Page at the root).
- (void)testTheSamplesAreInTheTwentyTenShape {
  NSString *dir = [[RDLSourceDirectory() stringByDeletingLastPathComponent]
      stringByAppendingPathComponent:@"RDLDesigner/Samples"];
  NSArray<NSString *> *files =
      [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL];
  NSUInteger checked = 0;
  for (NSString *file in files) {
    if (![[file pathExtension] isEqualToString:@"rdl"])
      continue;
    checked++;
    NSString *xml = [NSString stringWithContentsOfFile:
                                  [dir stringByAppendingPathComponent:file]
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];
    if (xml == nil) {
      XCTFail(@"%@", [NSString stringWithFormat:@"could not read %@", file]);
      continue;
    }
    if ([xml rangeOfString:@"<ReportSections>"].location == NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ has no ReportSection", file]);
    // Matched at four spaces of indent, a child of Report: they are legitimate inside the section.
    for (NSString *stray in @[ @"\n    <Body>", @"\n    <Width>", @"\n    <Page>",
                              @"\n    <PageHeader>", @"\n    <PageFooter>",
                              @"\n    <Name>" ])
      if ([xml rangeOfString:stray].location != NSNotFound)
        XCTFail(@"%@", [NSString stringWithFormat:@"%@ still has %@ under Report", file,
                                                  [stray stringByTrimmingCharactersInSet:
                                                      [NSCharacterSet whitespaceAndNewlineCharacterSet]]]);
    if ([xml rangeOfString:@"<TypeName>"].location != NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ writes TypeName unprefixed", file]);
    // The spec's names are Interval and ChartMajorTickMarks.
    for (NSString *invented in @[ @"<MajorTickMarks>", @"<MajorInterval>" ])
      if ([xml rangeOfString:invented].location != NSNotFound)
        XCTFail(@"%@", [NSString stringWithFormat:@"%@ still says %@", file, invented]);
  }
  if (checked < 11)
    XCTFail(@"%@", [NSString stringWithFormat:@"only %lu samples were checked",
                                              (unsigned long)checked]);
}

@end
