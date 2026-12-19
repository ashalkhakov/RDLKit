/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Rich text: the attributed-string codec, the formatting bar and the editor, expressions included.
#import "RDLDesignerTestSupport.h"
#import "RDLInspectorView.h"
#import "RDLPlainTextEdit.h"
#import <objc/runtime.h>

static CGFloat RDLLuminance(NSColor *color) {
  NSColor *c = [color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (c == nil)
    return -1;
  CGFloat r, g, b, a;
  [c getRed:&r green:&g blue:&b alpha:&a];
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

static NSMutableAttributedString *RDLSampleRichText(void) {
  NSFont *base = [NSFont fontWithName:@"Helvetica" size:12] ?: [NSFont systemFontOfSize:12];
  NSMutableAttributedString *s =
      [[NSMutableAttributedString alloc] initWithString:@"Hello world\nSecond line"
                                            attributes:@{NSFontAttributeName : base}];
  return s;
}


static RDLTextRun *RDLRun(NSString *value, RDLStyle *style) {
  RDLTextRun *run = [[RDLTextRun alloc] init];
  run.value = RDLV(value);
  run.style = style;
  return run;
}

static RDLParagraph *RDLParagraphOf(NSArray<RDLTextRun *> *runs) {
  RDLParagraph *paragraph = [[RDLParagraph alloc] init];
  paragraph.runs = [runs mutableCopy];
  return paragraph;
}

static NSString *RDLRunsOf(NSArray<RDLParagraph *> *paragraphs) {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLParagraph *paragraph in paragraphs) {
    NSMutableArray *runs = [NSMutableArray array];
    for (RDLTextRun *run in paragraph.runs)
      [runs addObject:run.value.source ?: @""];
    [out addObject:[runs componentsJoinedByString:@"|"]];
  }
  return [out componentsJoinedByString:@"/"];
}

@interface RDLRichTextTests : RDLDesignerTestCase
@end
@implementation RDLRichTextTests

- (void)testARichTextEditUndoesAsOneStep {
  RDLReport *report = [RDLReport emptyReportNamed:@"Undoing rich text"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Note";
  box.value = RDLV(@"Plain words");
  box.width = 2.5;
  box.height = 0.4;
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.selection selectItem:box inBandWithKey:@"body"];

  RDLRichTextEditor *editor = [RDLRichTextEditor editorForTextbox:box context:ctx];
  if (editor == nil) {
    XCTFail(@"%@", @"the rich-text panel should build for a text box");
    return;
  }
  // Applied through the editor, which is what makes it one undoable step.
  NSTextView *view = [editor valueForKey:@"textView"];
  NSMutableAttributedString *storage = [view textStorage];
  [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                              on:YES
                          inText:storage
                           range:NSMakeRange(0, 5)
                typingAttributes:nil];
  [ctx.editor setAttributedString:storage ofItem:box];

  if ([box.paragraphs count] == 0)
    XCTFail(@"%@", @"the formatted text should have reached the box as runs");
  if (![ctx.document.undoManager canUndo]) {
    XCTFail(@"%@", @"a rich-text edit should be on the undo stack");
    return;
  }
  NSString *wrote = [RDLEditor XMLStringForItem:box];

  [ctx.document.undoManager undo];
  if ([box.paragraphs count])
    XCTFail(@"one undo should take the runs back off, %lu paragraphs remain",
            (unsigned long)[box.paragraphs count]);
  if (![box.value.source isEqualToString:@"Plain words"])
    XCTFail(@"and the words should be as they were, they read '%@' (%lu)", box.value.source, (unsigned long)[box.value.source length]);

  [ctx.document.undoManager redo];
  if (![[RDLEditor XMLStringForItem:box] isEqualToString:wrote])
    XCTFail(@"%@", @"redo should put the formatted text back exactly");
}

// Typing into the field would write the runs away, so f(x) opens the rich-text editor.
- (void)testTheValueRowShowsTheRunsAndOpensTheRichEditor {
  RDLReport *report = [RDLReport emptyReportNamed:@"Rich"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Total";
  box.value = RDLV(@"Total: ");
  box.width = 2;
  box.height = 0.3;
  RDLParagraph *paragraph = [[RDLParagraph alloc] init];
  RDLTextRun *words = [[RDLTextRun alloc] init];
  words.value = RDLV(@"Total: ");
  RDLTextRun *sum = [[RDLTextRun alloc] init];
  sum.value = RDLV(@"=Sum(Fields!Amount.Value)");
  paragraph.runs = [@[ words, sum ] mutableCopy];
  box.paragraphs = [@[ paragraph ] mutableCopy];
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.selection selectItem:box inBandWithKey:@"body"];
  RDLInspectorView *inspector = [[RDLInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 263, 900)
                                                                context:ctx];
  [inspector reload];

  NSTextField *value = [inspector valueForKey:@"valueField"];
  NSAttributedString *shown = [value attributedStringValue];
  if ([[shown string] rangeOfString:@"Total: "].location == NSNotFound ||
      [[shown string] rangeOfString:@"=Sum(Fields!Amount.Value)"].location == NSNotFound)
    XCTFail(@"the field should show what the box says, it shows %@", [shown string]);
  if ([[shown string] rangeOfString:@"\n"].location != NSNotFound)
    XCTFail(@"%@", @"and show it on one line");
  NSRange expression = [[shown string] rangeOfString:@"=Sum"];
  id tint = [shown attribute:NSBackgroundColorAttributeName atIndex:expression.location
              effectiveRange:NULL];
  if (tint == nil)
    XCTFail(@"%@", @"an expression should read as a pill in the field");
  id wordsTint = [shown attribute:NSBackgroundColorAttributeName atIndex:0 effectiveRange:NULL];
  if (wordsTint != nil)
    XCTFail(@"%@", @"and the words around it should not");

  if ([value isEditable])
    XCTFail(@"%@", @"the value field is for reading, not for typing over the runs");
  NSButton *fx = [inspector valueForKey:@"valueExprButton"];
  if (![fx isEnabled])
    XCTFail(@"%@", @"f(x) should be the way in, whatever the text holds");
  if (!sel_isEqual([fx action], @selector(editRichText:)))
    XCTFail(@"f(x) should open the rich-text editor, it sends %@",
            NSStringFromSelector([fx action]));

  RDLTextbox *plain = [[RDLTextbox alloc] init];
  plain.name = @"Plain";
  plain.value = RDLV(@"Just words");
  plain.top = 1;
  plain.width = 2;
  plain.height = 0.3;
  [report.body.items addObject:plain];
  [ctx.selection selectItem:plain inBandWithKey:@"body"];
  if (![[[value attributedStringValue] string] isEqualToString:@"Just words"])
    XCTFail(@"a plain box should read as its words, it reads %@",
            [[value attributedStringValue] string]);
}

- (void)testRichTextCodec {

  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Box";
  item.style.fontSize = [RDLLength points:10];
  item.style.color = @"#1a1916";
  item.value = RDLV(@"plain text");

  // An untouched textbox must not grow a Paragraphs element it does not need.
  NSAttributedString *plain = [RDLRichTextCodec attributedStringForItem:item];
  if (![[plain string] isEqualToString:@"plain text"])
    XCTFail(@"%@", @"codec should surface the plain value");
  [RDLRichTextCodec applyAttributedString:plain toItem:item];
  if (item.paragraphs != nil)
    XCTFail(@"%@", @"round-tripping plain text should leave paragraphs nil");
  if (![item.value.source isEqualToString:@"plain text"])
    XCTFail(@"%@", @"round-tripping plain text should preserve the value");

  NSAttributedString *multi =
      [[NSAttributedString alloc] initWithString:@"one\ntwo"
                                      attributes:[RDLTextAttributes
                                                     attributesForStyle:item.style
                                                         paragraphAlign:RDLTextAlignUnspecified
                                                                  scale:1.0]];
  [RDLRichTextCodec applyAttributedString:multi toItem:item];
  if (item.paragraphs != nil)
    XCTFail(@"%@", @"plain multi-line text should not need Paragraphs");
  if (![item.value.source isEqualToString:@"one\ntwo"])
    XCTFail(@"%@", [NSString stringWithFormat:@"multi-line value %@", item.value]);

  NSMutableAttributedString *styled = [[NSMutableAttributedString alloc]
      initWithString:@"normal bold"
          attributes:[RDLTextAttributes attributesForStyle:item.style
                                           paragraphAlign:RDLTextAlignUnspecified
                                                    scale:1.0]];
  NSFont *boldFont = [[NSFontManager sharedFontManager]
      convertFont:[RDLTextAttributes fontForStyle:item.style scale:1.0]
      toHaveTrait:NSBoldFontMask];
  [styled addAttribute:NSFontAttributeName value:boldFont range:NSMakeRange(7, 4)];
  [RDLRichTextCodec applyAttributedString:styled toItem:item];
  if ([item.paragraphs count] != 1) {
    XCTFail(@"%@", [NSString stringWithFormat:@"styled text should give 1 paragraph, got %lu",
                                               (unsigned long)[item.paragraphs count]]);
  } else {
    RDLParagraph *para = item.paragraphs.firstObject;
    if ([para.runs count] != 2)
      XCTFail(@"%@", [NSString stringWithFormat:@"expected 2 runs, got %lu",
                                                 (unsigned long)[para.runs count]]);
    else {
      RDLTextRun *first = para.runs[0];
      RDLTextRun *second = para.runs[1];
      if (first.style != nil)
        XCTFail(@"%@", @"the run matching the item style should stay unstyled");
      if (second.style.fontWeight != RDLFontWeightBold)
        XCTFail(@"%@", [NSString stringWithFormat:@"bold run weight %ld",
                                                   (long)second.style.fontWeight]);
      if ([second.style.fontFamily length])
        XCTFail(@"%@", @"a run style should be sparse, not restate the family");
    }
  }
  if (![[item textAsWritten] isEqualToString:@"normal bold"])
    XCTFail(@"%@", @"the paragraphs should hold the whole text");

  RDLStyle *centered = [RDLStyle styleByMerging:nil over:item.style];
  centered.textAlign = RDLTextAlignCenter;
  NSAttributedString *centeredText =
      [[NSAttributedString alloc] initWithString:@"middle"
                                      attributes:[RDLTextAttributes
                                                     attributesForStyle:centered
                                                         paragraphAlign:RDLTextAlignUnspecified
                                                                  scale:1.0]];
  [RDLRichTextCodec applyAttributedString:centeredText toItem:item];
  if ([item.paragraphs count] != 1 ||
      [item.paragraphs.firstObject style].textAlign != RDLTextAlignCenter)
    XCTFail(@"%@", @"a differing paragraph alignment should be recorded");

  // A trailing newline means a real final empty paragraph, not a dropped one.
  NSAttributedString *trailing =
      [[NSAttributedString alloc] initWithString:@"line\n"
                                      attributes:[RDLTextAttributes
                                                     attributesForStyle:item.style
                                                         paragraphAlign:RDLTextAlignUnspecified
                                                                  scale:1.0]];
  NSMutableArray *paras = nil;
  [RDLRichTextCodec applyAttributedString:trailing toItem:item];
  if (![item.value.source isEqualToString:@"line\n"])
    XCTFail(@"%@", [NSString stringWithFormat:@"trailing newline value %@", item.value]);
  (void)paras;

  RDLTextbox *round = [[RDLTextbox alloc] init];
  round.style.fontSize = [RDLLength points:10];
  RDLParagraph *rp = [[RDLParagraph alloc] init];
  RDLTextRun *ra = [[RDLTextRun alloc] init];
  ra.value = RDLV(@"a");
  RDLTextRun *rb = [[RDLTextRun alloc] init];
  rb.value = RDLV(@"b");
  RDLStyle *redBold = [[RDLStyle alloc] init];
  redBold.fontWeight = RDLFontWeightBold;
  redBold.color = @"#cc0000";
  rb.style = redBold;
  [rp.runs addObject:ra];
  [rp.runs addObject:rb];
  round.paragraphs = [NSMutableArray arrayWithObject:rp];
  round.value = RDLV(@"ab");
  NSAttributedString *asText = [RDLRichTextCodec attributedStringForItem:round];
  [RDLRichTextCodec applyAttributedString:asText toItem:round];
  if ([round.paragraphs count] != 1 || [[round.paragraphs.firstObject runs] count] != 2)
    XCTFail(@"%@", @"a styled round trip should keep its two runs");
  else {
    RDLTextRun *back = [round.paragraphs.firstObject runs][1];
    if (back.style.fontWeight != RDLFontWeightBold)
      XCTFail(@"%@", @"round trip lost the run weight");
    if (![[back.style.color lowercaseString] isEqualToString:@"#cc0000"])
      XCTFail(@"%@", [NSString stringWithFormat:@"round trip colour %@", back.style.color]);
  }

  if (![RDLRichTextCodec attributedStringIsRich:styled forItem:item])
    XCTFail(@"%@", @"attributedStringIsRich: should agree that styled text is rich");
  if ([RDLRichTextCodec attributedStringIsRich:multi forItem:item])
    XCTFail(@"%@", @"attributedStringIsRich: should call plain multi-line text plain");
}

// This used to replace the paragraphs with nothing, so correcting one word lost every run's styling.
- (void)testAPlainEditChangesOnlyTheRunsItTouches {
  RDLStyle *bold = [[RDLStyle alloc] init];
  bold.fontWeight = RDLFontWeightBold;
  RDLStyle *italic = [[RDLStyle alloc] init];
  italic.fontStyle = RDLFontStyleItalic;
  RDLTextRun *label = RDLRun(@"Total: ", bold);
  label.toolTip = [RDLValue literal:@"what this is"];
  NSArray *paragraphs = @[ RDLParagraphOf(@[ label, RDLRun(@"=Sum(Fields!A.Value)", nil), RDLRun(@" items", italic) ]) ];
  NSString *text = @"Total: =Sum(Fields!A.Value) items";
  if (![RDLTextOfParagraphs(paragraphs) isEqualToString:text])
    XCTFail(@"the paragraphs read %@", RDLTextOfParagraphs(paragraphs));

  NSArray<NSArray<NSString *> *> *cases = @[
    @[ @"Sum: =Sum(Fields!A.Value) items", @"Sum: |=Sum(Fields!A.Value)| items" ],
    @[ @"Total: =Sum(Fields!A.Value) items now", @"Total: |=Sum(Fields!A.Value)| items now" ],
    // Typed right after an expression goes into the literal run after.
    @[ @"Total: =Sum(Fields!A.Value)! items", @"Total: |=Sum(Fields!A.Value)|! items" ],
    @[ @"Total: x=Sum(Fields!A.Value) items", @"Total: x|=Sum(Fields!A.Value)| items" ],
    @[ @"Total: =Sum(Fields!B.Value) items", @"Total: |=Sum(Fields!B.Value)| items" ],
    @[ @"Totems", @"Tot|ems" ],
    @[ @"Hi", @"Hi" ],
  ];
  for (NSArray<NSString *> *c in cases) {
    NSMutableArray<RDLParagraph *> *edited = RDLParagraphsEditedAsText(paragraphs, text, c[0]);
    if (![RDLRunsOf(edited) isEqualToString:c[1]]) {
      XCTFail(@"typing %@ gave runs %@, not %@", c[0], RDLRunsOf(edited), c[1]);
      continue;
    }
    if (![RDLTextOfParagraphs(edited) isEqualToString:c[0]])
      XCTFail(@"typing %@ gave the text %@", c[0], RDLTextOfParagraphs(edited));
    RDLTextRun *first = edited[0].runs[0];
    if (first.style != bold || ![[first.toolTip source] isEqualToString:@"what this is"])
      XCTFail(@"typing %@ lost the first run's style or tooltip", c[0]);
  }
  // The paragraphs given are left as they were, for undo to put back.
  if (![RDLTextOfParagraphs(paragraphs) isEqualToString:text] || ![label.value.source isEqualToString:@"Total: "])
    XCTFail(@"%@", @"the edit should not change the paragraphs it was given");

  NSArray *pair = @[ RDLParagraphOf(@[ RDLRun(@"=Fields!A.Value", italic), RDLRun(@"=Fields!B.Value", nil) ]) ];
  NSMutableArray *between = RDLParagraphsEditedAsText(pair, @"=Fields!A.Value=Fields!B.Value",
                                                      @"=Fields!A.Value - =Fields!B.Value");
  if (![RDLRunsOf(between) isEqualToString:@"=Fields!A.Value| - |=Fields!B.Value"])
    XCTFail(@"between expressions the runs are %@", RDLRunsOf(between));
  else if (((RDLParagraph *)between[0]).runs[1].style != italic)
    XCTFail(@"%@", @"the new run should look like the text before it");

  RDLParagraph *listed = RDLParagraphOf(@[ RDLRun(@"Body", italic) ]);
  listed.listStyle = RDLListStyleBulleted;
  listed.listLevel = 1;
  NSArray *two = @[ RDLParagraphOf(@[ RDLRun(@"Head", bold) ]), listed ];
  NSMutableArray<RDLParagraph *> *second = RDLParagraphsEditedAsText(two, @"Head\nBody", @"Head\nBody text");
  if (![RDLRunsOf(second) isEqualToString:@"Head/Body text"] || second[1].listStyle != RDLListStyleBulleted)
    XCTFail(@"editing the second paragraph gave %@", RDLRunsOf(second));
  NSMutableArray<RDLParagraph *> *joined = RDLParagraphsEditedAsText(two, @"Head\nBody", @"HeadBody");
  if (![RDLRunsOf(joined) isEqualToString:@"Head|Body"] || joined[0].listStyle != RDLListStyleUnspecified)
    XCTFail(@"deleting the line break gave %@", RDLRunsOf(joined));

  if (RDLParagraphsEditedAsText(two, @"Head\nBody", @"Head\nBo\ndy") != nil)
    XCTFail(@"%@", @"a new line break should not be carried into the runs");
  if (RDLParagraphsEditedAsText(two, @"Something else", @"Head") != nil)
    XCTFail(@"%@", @"an edit of other text should not be carried into these runs");
}

- (void)testEditingARichTextBoxAsTextKeepsItRich {
  RDLReport *report = [RDLReport emptyReportNamed:@"Rich"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Rich";
  RDLStyle *bold = [[RDLStyle alloc] init];
  bold.fontWeight = RDLFontWeightBold;
  NSArray *before = @[ RDLParagraphOf(@[ RDLRun(@"Dear ", nil), RDLRun(@"=Fields!Name.Value", bold) ]) ];
  box.paragraphs = [before mutableCopy];
  [report.body.items addObject:box];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  RDLEditor *editor = [[RDLEditor alloc] initWithDocument:doc];

  [editor setPlainValue:@"Hello =Fields!Name.Value" ofItem:box];
  if (box.value != nil || ![[box textAsWritten] isEqualToString:@"Hello =Fields!Name.Value"])
    XCTFail(@"the box reads %@ / %@", box.value, [box textAsWritten]);
  if (![RDLRunsOf(box.paragraphs) isEqualToString:@"Hello |=Fields!Name.Value"] ||
      box.paragraphs[0].runs[1].style != bold)
    XCTFail(@"the runs are %@", RDLRunsOf(box.paragraphs));

  [doc.undoManager undo];
  if (box.value != nil || ![[box textAsWritten] isEqualToString:@"Dear =Fields!Name.Value"] || box.paragraphs[0] != before[0])
    XCTFail(@"one undo should put the text and the very same runs back: %@", RDLRunsOf(box.paragraphs));
}

- (void)testRichTextFormatter {
  NSFontManager *fm = [NSFontManager sharedFontManager];

  NSMutableAttributedString *text = RDLSampleRichText();
  RDLRichTextState *state = [RDLRichTextFormatter stateOfText:text
                                                         range:NSMakeRange(0, 5)
                                              typingAttributes:@{}];
  if (state.bold != RDLTriStateOff || state.italic != RDLTriStateOff)
    XCTFail(@"%@", @"plain text should read as unbold and unitalic");
  // Helvetica is not installed everywhere; on a bare Linux box this falls back to DejaVu Sans.
  NSFont *expected = [text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
  if (![state.fontFamily isEqualToString:[expected familyName]] ||
      fabs(state.fontSize - 12) > 0.01)
    XCTFail(@"%@", [NSString stringWithFormat:@"family/size read as %@/%g, expected %@/12",
                                               state.fontFamily, (double)state.fontSize,
                                               [expected familyName]]);

  // A button showing plain "on" or "off" for a mixed selection would be lying.
  [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                               on:YES
                           inText:text
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  RDLRichTextState *boldPart = [RDLRichTextFormatter stateOfText:text
                                                            range:NSMakeRange(0, 5)
                                                 typingAttributes:@{}];
  if (boldPart.bold != RDLTriStateOn)
    XCTFail(@"%@", @"the bolded run should read as bold");
  RDLRichTextState *spanning = [RDLRichTextFormatter stateOfText:text
                                                            range:NSMakeRange(0, 11)
                                                 typingAttributes:@{}];
  if (spanning.bold != RDLTriStateMixed)
    XCTFail(@"%@", @"a selection of bold and unbold text should read as mixed");

  [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                               on:NO
                           inText:text
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  if ([RDLRichTextFormatter stateOfText:text range:NSMakeRange(0, 11) typingAttributes:@{}].bold !=
      RDLTriStateOff)
    XCTFail(@"%@", @"unbolding should undo bolding");

  NSMutableAttributedString *untouched = RDLSampleRichText();
  NSString *before = [untouched string];
  NSDictionary *typing = [RDLRichTextFormatter
        setTrait:RDLRichTextTraitItalic
              on:YES
          inText:untouched
           range:NSMakeRange(3, 0)
typingAttributes:@{NSFontAttributeName : [NSFont fontWithName:@"Helvetica" size:12]
                                             ?: [NSFont systemFontOfSize:12]}];
  if (![[untouched string] isEqualToString:before])
    XCTFail(@"%@", @"an empty selection should not change the text");
  if (([fm traitsOfFont:typing[NSFontAttributeName]] & NSItalicFontMask) == 0)
    XCTFail(@"%@", @"an empty selection should leave italic in the typing attributes");
  if ([RDLRichTextFormatter stateOfText:untouched
                                   range:NSMakeRange(3, 0)
                        typingAttributes:typing].italic != RDLTriStateOn)
    XCTFail(@"%@", @"the bar should read the typing attributes when there is no selection");

  NSMutableAttributedString *marks = RDLSampleRichText();
  [RDLRichTextFormatter setTrait:RDLRichTextTraitUnderline
                               on:YES
                           inText:marks
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  [RDLRichTextFormatter setTrait:RDLRichTextTraitStrikethrough
                               on:YES
                           inText:marks
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  RDLRichTextState *marked = [RDLRichTextFormatter stateOfText:marks
                                                           range:NSMakeRange(0, 5)
                                                typingAttributes:@{}];
  if (marked.underline != RDLTriStateOn || marked.strikethrough != RDLTriStateOn)
    XCTFail(@"%@", @"underline and strikethrough should both apply");

  // The reason this goes through NSFontManager rather than building a font.
  NSMutableAttributedString *mixed = RDLSampleRichText();
  [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                               on:YES
                           inText:mixed
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  [RDLRichTextFormatter setFontSize:20
                              inText:mixed
                               range:NSMakeRange(6, 5)
                    typingAttributes:@{}];
  [RDLRichTextFormatter setFontFamily:@"Times New Roman"
                                inText:mixed
                                 range:NSMakeRange(0, 11)
                      typingAttributes:@{}];
  NSFont *firstFont = [mixed attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
  NSFont *lastFont = [mixed attribute:NSFontAttributeName atIndex:8 effectiveRange:NULL];
  if (([fm traitsOfFont:firstFont] & NSBoldFontMask) == 0)
    XCTFail(@"%@", @"changing the family should not drop bold");
  if (fabs([lastFont pointSize] - 20) > 0.01)
    XCTFail(@"%@", @"changing the family should not drop a run's size");

  NSMutableAttributedString *coloured = RDLSampleRichText();
  [RDLRichTextFormatter setColor:[NSColor redColor]
                           inText:coloured
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  NSColor *got = [coloured attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
  if (![got isEqual:[NSColor redColor]])
    XCTFail(@"%@", @"the colour well should colour the selection");

  NSMutableAttributedString *aligned = RDLSampleRichText();
  [RDLRichTextFormatter setAlignment:NSCenterTextAlignment
                               inText:aligned
                                range:NSMakeRange(2, 1)
                     typingAttributes:@{}];
  NSParagraphStyle *firstPara =
      [aligned attribute:NSParagraphStyleAttributeName atIndex:9 effectiveRange:NULL];
  NSParagraphStyle *secondPara =
      [aligned attribute:NSParagraphStyleAttributeName atIndex:15 effectiveRange:NULL];
  if ([firstPara alignment] != NSCenterTextAlignment)
    XCTFail(@"%@", @"aligning part of a line should align the whole paragraph");
  if (secondPara != nil && [secondPara alignment] == NSCenterTextAlignment)
    XCTFail(@"%@", @"aligning one paragraph should leave the next alone");
  RDLRichTextState *bothParas = [RDLRichTextFormatter stateOfText:aligned
                                                             range:NSMakeRange(0, [aligned length])
                                                  typingAttributes:@{}];
  if (!bothParas.alignmentMixed)
    XCTFail(@"%@", @"two differently aligned paragraphs should read as mixed");

  // Opening the rich-text panel ends editing in the value field, which once wiped the runs.
  {
    RDLDocument *doc = [[RDLDocument alloc] initWithReport:[RDLReport emptyReportNamed:@"Runs"]];
    RDLEditor *editor = [[RDLEditor alloc] initWithDocument:doc];
    RDLTextbox *item = [[RDLTextbox alloc] init];
    item.name = @"Greeting";
    item.value = RDLV(@"Dear reader,");
    item.style.fontFamily = @"Georgia";
    item.style.fontSize = [RDLLength points:12];
    [doc.report.body.items addObject:item];

    NSMutableAttributedString *rich =
        [[RDLRichTextCodec attributedStringForItem:item] mutableCopy];
    [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                                 on:YES
                             inText:rich
                              range:NSMakeRange(0, [rich length])
                   typingAttributes:@{}];
    [editor setAttributedString:rich ofItem:item];
    if ([item.paragraphs count] == 0) {
      XCTFail(@"%@", @"bolding the whole value should store Paragraphs");
    } else {
      [editor setPlainValue:@"Dear reader," ofItem:item];
      if ([item.paragraphs count] == 0)
        XCTFail(@"%@", @"an unchanged value field must not clear the rich-text runs");
      NSAttributedString *back = [RDLRichTextCodec attributedStringForItem:item];
      if ([RDLRichTextFormatter stateOfText:back
                                       range:NSMakeRange(0, [back length])
                            typingAttributes:@{}].bold != RDLTriStateOn)
        XCTFail(@"%@", @"bold should still be there after the field loses focus");
      [editor setPlainValue:@"Hello there," ofItem:item];
      if (![[item textAsWritten] isEqualToString:@"Hello there,"])
        XCTFail(@"%@", @"typing a new value should store it");
      NSAttributedString *typed = [RDLRichTextCodec attributedStringForItem:item];
      if (![[typed string] isEqualToString:@"Hello there,"] ||
          [RDLRichTextFormatter stateOfText:typed
                                      range:NSMakeRange(0, [typed length])
                           typingAttributes:@{}].bold != RDLTriStateOn)
        XCTFail(@"%@", @"typing a new value should keep the runs it was typed into");
    }
  }

  // The fill once raised asking a textbox for `source`, between storing the value and the paragraphs.
  {
    RDLTextbox *box = [[RDLTextbox alloc] init];
    box.name = @"Greeting";
    box.value = RDLV(@"Dear reader,");
    RDLFieldBindings *bindings = [[RDLFieldBindings alloc] init];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 100, 22)];
    [bindings bind:field
           keyPath:@"source"
             scope:RDLFieldScopeItem
              kind:RDLFieldKindPopUpIndex
            values:@[ @0, @1 ]
       placeholder:nil];
    @try {
      [bindings fillFromItem:box band:nil report:nil];
    } @catch (NSException *e) {
      XCTFail(@"%@", [NSString stringWithFormat:
                          @"filling a binding a textbox lacks raised %@", [e name]]);
    }
  }

  // Anything the toolbar can do that RDL cannot store would be lost silently.
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"T";
  box.value = RDLV(@"Hello world");
  NSMutableAttributedString *toSave = RDLSampleRichText();
  [RDLRichTextFormatter setTrait:RDLRichTextTraitBold
                               on:YES
                           inText:toSave
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  [RDLRichTextFormatter setTrait:RDLRichTextTraitUnderline
                               on:YES
                           inText:toSave
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  [RDLRichTextFormatter setColor:[NSColor redColor]
                           inText:toSave
                            range:NSMakeRange(0, 5)
                 typingAttributes:@{}];
  [RDLRichTextFormatter setAlignment:NSCenterTextAlignment
                               inText:toSave
                                range:NSMakeRange(0, 5)
                     typingAttributes:@{}];
  [RDLRichTextCodec applyAttributedString:toSave toItem:box];
  if ([box.paragraphs count] == 0) {
    XCTFail(@"%@", @"formatted text should produce Paragraphs");
    return;
  }
  NSAttributedString *reloaded = [RDLRichTextCodec attributedStringForItem:box];
  RDLRichTextState *back = [RDLRichTextFormatter stateOfText:reloaded
                                                        range:NSMakeRange(0, 5)
                                             typingAttributes:@{}];
  if (back.bold != RDLTriStateOn)
    XCTFail(@"%@", @"bold should survive the round trip through RDL");
  if (back.underline != RDLTriStateOn)
    XCTFail(@"%@", @"underline should survive the round trip through RDL");
  if (back.alignment != NSCenterTextAlignment)
    XCTFail(@"%@", @"alignment should survive the round trip through RDL");
}

- (void)testRichTextExpressionRuns {
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Greeting";
  box.style.fontFamily = @"Georgia";

  RDLParagraph *para = [[RDLParagraph alloc] init];
  RDLTextRun *hello = [[RDLTextRun alloc] init];
  hello.value = RDLV(@"Dear ");
  RDLTextRun *name = [[RDLTextRun alloc] init];
  name.value = RDLV(@"=Fields!Customer.Value");
  RDLTextRun *rest = [[RDLTextRun alloc] init];
  rest.value = RDLV(@", thank you.");
  [para.runs addObject:hello];
  [para.runs addObject:name];
  [para.runs addObject:rest];
  box.paragraphs = [NSMutableArray arrayWithObject:para];

  NSAttributedString *text = [RDLRichTextCodec attributedStringForItem:box];
  NSRange marked = NSMakeRange(NSNotFound, 0);
  id value = [text attribute:RDLExpressionRunAttributeName
                     atIndex:[@"Dear " length]
              effectiveRange:&marked];
  if (![value isEqualToString:@"=Fields!Customer.Value"]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the run is marked %@", value]);
    return;
  }
  if (marked.location != [@"Dear " length] ||
      marked.length != [@"=Fields!Customer.Value" length])
    XCTFail(@"%@", @"the mark does not cover exactly the expression run");
  if ([text attribute:RDLExpressionRunAttributeName atIndex:0 effectiveRange:NULL] != nil)
    XCTFail(@"%@", @"the literal text before it should not be marked");

  RDLTextbox *out = [[RDLTextbox alloc] init];
  out.style = box.style;
  [RDLRichTextCodec applyAttributedString:text toItem:out];
  RDLParagraph *back = [out.paragraphs firstObject];
  if ([back.runs count] != 3) {
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu runs came back, expected 3",
                                              (unsigned long)[back.runs count]]);
    return;
  }
  if (![[back.runs[1] value].source isEqualToString:@"=Fields!Customer.Value"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the middle run reads %@",
                                              [back.runs[1] value]]);
  if (![[back.runs[0] value].source isEqualToString:@"Dear "])
    XCTFail(@"%@", @"the literal runs should survive unchanged");

  // So what the editor inserts is already an expression run rather than text to be recognised later.
  NSAttributedString *fresh = [RDLRichTextCodec expressionRun:@"=Sum(Fields!Due.Value)"
                                                    baseStyle:box.style];
  if ([fresh attribute:RDLExpressionRunAttributeName atIndex:0 effectiveRange:NULL] == nil)
    XCTFail(@"%@", @"an inserted expression should be marked from the start");
}

- (void)testRichTextPillsAreAtomic {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLTextbox *box = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTextbox class]]) {
      box = (RDLTextbox *)it;
      break;
    }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLRichTextEditor *ed = [RDLRichTextEditor editorForTextbox:box context:ctx];
  if (ed == nil) {
    XCTFail(@"%@", @"RDLRichTextEditor.xib did not load");
    return;
  }
  NSTextView *tv = [ed valueForKey:@"textView"];
  NSAttributedString *run = [RDLRichTextCodec expressionRun:@"=Fields!Total.Value"
                                                  baseStyle:box.style];
  [[tv textStorage] setAttributedString:[[NSAttributedString alloc] initWithString:@"AB"]];
  [[tv textStorage] insertAttributedString:run atIndex:1];

  NSRange inside = NSMakeRange(1 + [@"=Fields" length], 0);
  NSRange adjusted = [ed textView:tv
      willChangeSelectionFromCharacterRange:NSMakeRange(0, 0)
                           toCharacterRange:inside];
  if (adjusted.location != 1 || adjusted.length != [run length])
    XCTFail(@"%@", [NSString stringWithFormat:@"a caret inside the pill became %@",
                                              NSStringFromRange(adjusted)]);

  NSRange across = [ed textView:tv
      willChangeSelectionFromCharacterRange:NSMakeRange(0, 0)
                           toCharacterRange:NSMakeRange(0, 3)];
  if (NSMaxRange(across) != 1 + [run length])
    XCTFail(@"%@", [NSString stringWithFormat:@"a selection across the edge became %@",
                                              NSStringFromRange(across)]);

  NSRange plain = [ed textView:tv
      willChangeSelectionFromCharacterRange:NSMakeRange(0, 0)
                           toCharacterRange:NSMakeRange(0, 1)];
  if (!NSEqualRanges(plain, NSMakeRange(0, 1)))
    XCTFail(@"%@", @"a selection clear of the pill should be left alone");
}

- (void)testRichTextEditorTakesExpressions {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLTextbox *box = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTextbox class]]) {
      box = (RDLTextbox *)it;
      break;
    }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLRichTextEditor *ed = [RDLRichTextEditor editorForTextbox:box context:ctx];
  if (ed == nil) {
    XCTFail(@"%@", @"RDLRichTextEditor.xib did not load");
    return;
  }
  NSWindow *panel = [ed valueForKey:@"window"];
  if (RDLFindButtonTitled([panel contentView], @"Insert Expression…") == nil)
    XCTFail(@"%@", @"the rich-text editor offers no way to insert an expression");
  // Without the report the picker would list functions and nothing else.
  if ([ed valueForKey:@"report"] != report)
    XCTFail(@"%@", @"the editor was not given the report the picker draws on");
}

- (void)testRichTextEditorPaper {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLTextbox *box = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTextbox class]]) {
      box = (RDLTextbox *)it;
      break;
    }
  if (box == nil) {
    XCTFail(@"%@", @"the letter sample has no textbox to edit");
    return;
  }

  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLRichTextEditor *editor = [RDLRichTextEditor editorForTextbox:box context:ctx];
  if (editor == nil) {
    XCTFail(@"%@", @"RDLRichTextEditor.xib did not load");
    return;
  }
  NSTextView *tv = [editor valueForKey:@"textView"];
  if (tv == nil) {
    XCTFail(@"%@", @"the text view outlet is not connected");
    return;
  }

  NSColor *paper = [RDLRichTextEditor paperColorForItem:box];
  if (![tv drawsBackground])
    XCTFail(@"%@", @"the text view does not paint its background, so the desktop shows through");
  for (NSString *bad in @[
         RDLColorMismatch([tv backgroundColor], paper, @"the text view") ?: @"",
         RDLColorMismatch([[tv enclosingScrollView] backgroundColor], paper,
                          @"the scroll view") ?: @"",
         RDLColorMismatch([[[tv enclosingScrollView] contentView] backgroundColor], paper,
                          @"the clip view") ?: @"" ])
    if ([bad length])
      XCTFail(@"%@", bad);

  NSColor *ink = [RDLRichTextEditor inkColorForItem:box];
  // NSCalibratedWhite conversion can return nil, which reads as 0: black paper, the very failure this detects.
  CGFloat inkLuma = RDLLuminance(ink), paperLuma = RDLLuminance(paper);
  if (fabs(inkLuma - paperLuma) < 0.25)
    XCTFail(@"%@", [NSString stringWithFormat:
                                @"ink %.2f on paper %.2f is not readable (background %@)",
                                inkLuma, paperLuma, box.style.backgroundColor]);
}

// Otherwise the first thing the editor does is turn the expression into a literal.
- (void)testPlainExpressionOpensAsARun {
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Total";
  box.value = RDLV(@"=Sum(Fields!Amount.Value)");

  NSAttributedString *text = [RDLRichTextCodec attributedStringForItem:box];
  NSRange marked = NSMakeRange(NSNotFound, 0);
  id value = [text attribute:RDLExpressionRunAttributeName atIndex:0 effectiveRange:&marked];
  if (![value isEqualToString:box.value.source]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the value is marked %@", value]);
    return;
  }
  if (marked.length != [text length])
    XCTFail(@"%@", @"the whole value is the expression, so the whole of it is the run");

  // RDL writes the simpler shape when there is no formatting to keep.
  RDLTextbox *out = [[RDLTextbox alloc] init];
  out.style = box.style;
  [RDLRichTextCodec applyAttributedString:text toItem:out];
  if (![out.value.source isEqualToString:@"=Sum(Fields!Amount.Value)"])
    XCTFail(@"%@", [NSString stringWithFormat:@"it came back as %@", out.value]);

  NSMutableAttributedString *mixed = [text mutableCopy];
  [mixed appendAttributedString:[[NSAttributedString alloc] initWithString:@" due"]];
  RDLTextbox *rich = [[RDLTextbox alloc] init];
  rich.style = box.style;
  [RDLRichTextCodec applyAttributedString:mixed toItem:rich];
  RDLTextRun *first = [[[rich.paragraphs firstObject] runs] firstObject];
  if (![first.value.source isEqualToString:@"=Sum(Fields!Amount.Value)"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the expression run reads %@", first.value]);

  // Keeps the mark meaning "deliberately an expression".
  RDLTextbox *literal = [[RDLTextbox alloc] init];
  literal.value = RDLV(@"Total");
  NSAttributedString *plain = [RDLRichTextCodec attributedStringForItem:literal];
  if ([plain attribute:RDLExpressionRunAttributeName atIndex:0 effectiveRange:NULL] != nil)
    XCTFail(@"%@", @"a literal should not be marked as an expression");
}

// The mark breaks the attribute run, so identically styled text and expression stay separate runs.
- (void)testExpressionRunSurvivesIdenticalStyling {
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.style.fontFamily = @"Georgia";
  box.style.fontSize = [RDLLength points:11];

  NSDictionary *base = [RDLTextAttributes attributesForStyle:box.style
                                              paragraphAlign:RDLTextAlignUnspecified
                                                       scale:1.0];
  NSMutableAttributedString *text =
      [[NSMutableAttributedString alloc] initWithString:@"Due " attributes:base];
  [text appendAttributedString:[RDLRichTextCodec expressionRun:@"=Fields!Total.Value"
                                                     baseStyle:box.style]];
  [text appendAttributedString:[[NSAttributedString alloc] initWithString:@" today"
                                                              attributes:base]];

  [RDLRichTextCodec applyAttributedString:text toItem:box];
  RDLParagraph *para = [box.paragraphs firstObject];
  if ([para.runs count] != 3) {
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu runs; the expression should be one of three",
                                              (unsigned long)[para.runs count]]);
    return;
  }
  if (![[para.runs[1] value].source isEqualToString:@"=Fields!Total.Value"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the middle run reads %@",
                                              [para.runs[1] value]]);
  if (![[para.runs[0] value].source isEqualToString:@"Due "] ||
      ![[para.runs[2] value].source isEqualToString:@" today"])
    XCTFail(@"%@", @"the literals around it should come back unchanged");
}


- (void)testParagraphLayoutAndListsSurviveTheEditor {
  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Steps";
  NSMutableArray *paras = [NSMutableArray array];
  for (NSString *value in @[ @"Mix", @"=Fields!Step.Value", @"Notes" ]) {
    RDLParagraph *para = [[RDLParagraph alloc] init];
    RDLTextRun *run = [[RDLTextRun alloc] init];
    run.value = RDLV(value);
    [para.runs addObject:run];
    [paras addObject:para];
  }
  ((RDLParagraph *)paras[0]).listStyle = RDLListStyleNumbered;
  ((RDLParagraph *)paras[0]).listLevel = 1;
  ((RDLParagraph *)paras[1]).listStyle = RDLListStyleNumbered;
  ((RDLParagraph *)paras[1]).listLevel = 1;
  ((RDLParagraph *)paras[2]).leftIndent = [RDLLength points:12];
  ((RDLParagraph *)paras[2]).spaceAfter = [RDLLength points:4];
  item.paragraphs = paras;

  NSAttributedString *shown = [RDLRichTextCodec attributedStringForItem:item];
  if (![[shown string] isEqualToString:@"1.\tMix\n2.\t=Fields!Step.Value\nNotes"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the editor should show the markers: %@", [shown string]]);
  NSRange expr = [[shown string] rangeOfString:@"=Fields!Step.Value"];
  if (![[shown attribute:RDLExpressionRunAttributeName atIndex:expr.location effectiveRange:NULL]
          isEqualToString:@"=Fields!Step.Value"])
    XCTFail(@"%@", @"the expression run after a marker should still be marked");

  [RDLRichTextCodec applyAttributedString:shown toItem:item];
  NSArray<RDLParagraph *> *back = item.paragraphs;
  if ([back count] != 3) {
    XCTFail(@"%@", [NSString stringWithFormat:@"three paragraphs should come back, not %lu",
                                              (unsigned long)[back count]]);
    return;
  }
  NSString *first = [back[0].runs.firstObject value].source, *second = [back[1].runs.firstObject value].source;
  if (![first isEqualToString:@"Mix"] || ![second isEqualToString:@"=Fields!Step.Value"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the markers should stay out of the runs: %@, %@",
                                              first, second]);
  if (back[0].listStyle != RDLListStyleNumbered || back[1].listLevel != 1 ||
      [back[2].leftIndent points] != 12 || [back[2].spaceAfter points] != 4)
    XCTFail(@"%@", @"the paragraphs' layout should come back from the editor");
}


- (void)testParagraphsAreListedAndIndentedInTheEditor {
  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Steps";
  item.value = RDLV(@"Mix\nFire\nGlaze");
  NSAttributedString *text = [RDLRichTextCodec attributedStringForItem:item];
  NSRange selection = NSMakeRange(5, 6);  // "ire\nGl": the second and third
  NSAttributedString *listed = [RDLRichTextEditor text:text
                                                forItem:item
                              changingParagraphsInRange:selection
                                                   with:^(RDLParagraph *layout) {
                                                     layout.listStyle = RDLListStyleNumbered;
                                                     layout.listLevel = 1;
                                                   }
                                              selection:&selection];
  if (![[listed string] isEqualToString:@"Mix\n1.\tFire\n2.\tGlaze"])
    XCTFail(@"the second and third should be numbered, read %@", [listed string]);
  if (![[[listed string] substringWithRange:selection] isEqualToString:@"1.\tFire\n2.\tGlaze"])
    XCTFail(@"the numbered paragraphs should stay selected, select %@", [[listed string] substringWithRange:selection]);
  NSAttributedString *nested = [RDLRichTextEditor text:listed
                                                 forItem:item
                               changingParagraphsInRange:NSMakeRange([[listed string] length] - 1, 0)
                                                    with:^(RDLParagraph *layout) {
                                                      layout.listLevel += 1;
                                                    }
                                               selection:NULL];
  if (![[nested string] isEqualToString:@"Mix\n1.\tFire\n1.\tGlaze"])
    XCTFail(@"the third should be numbered afresh a level in, reads %@", [nested string]);
  NSAttributedString *ended = [RDLRichTextEditor text:nested
                                                forItem:item
                              changingParagraphsInRange:NSMakeRange(0, [[nested string] length])
                                                   with:^(RDLParagraph *layout) {
                                                     layout.listStyle = RDLListStyleUnspecified;
                                                     layout.listLevel = 0;
                                                   }
                                              selection:NULL];
  if (![[ended string] isEqualToString:@"Mix\nFire\nGlaze"])
    XCTFail(@"ending the list should take the markers away, reads %@", [ended string]);
  [RDLRichTextCodec applyAttributedString:ended toItem:item];
  if (item.paragraphs != nil && [item.paragraphs[1] listStyle] != RDLListStyleUnspecified)
    XCTFail(@"%@", @"the paragraphs should not be a list any more");

  RDLReport *report = [RDLReport emptyReportNamed:@"Rich"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Box";
  box.value = RDLV(@"One\nTwo");
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLRichTextEditor *ed = [RDLRichTextEditor editorForTextbox:box context:ctx];
  NSTextView *view = [ed valueForKey:@"textView"];
  [view setSelectedRange:NSMakeRange(0, [[view string] length])];
  NSPopUpButton *lists = [ed valueForKey:@"listPop"];
  [lists selectItemWithTitle:@"Bulleted list"];
  [ed listStyleChanged:lists];
  [ed indent:nil];
  if (![[view string] isEqualToString:@"\u25E6\tOne\n\u25E6\tTwo"])
    XCTFail(@"the panel should bullet both a level in, reads %@", [view string]);
  [view setSelectedRange:NSMakeRange(1, 0)];
  if (![[lists titleOfSelectedItem] isEqualToString:@"Bulleted list"])
    XCTFail(@"the popup should say the caret is in a bulleted list, says %@", [lists titleOfSelectedItem]);
  // A change of selection shows the list the caret is in.
  [view setSelectedRange:NSMakeRange(0, [[view string] length])];
  [lists selectItemWithTitle:@"Not a list"];
  [ed listStyleChanged:lists];
  [ed indent:nil];
  [ed indent:nil];
  [ed outdent:nil];
  [RDLRichTextCodec applyAttributedString:[view textStorage] toItem:box];
  if (![[box.paragraphs[0] leftIndent] isKindOfClass:[RDLLength class]] ||
      fabs([box.paragraphs[0].leftIndent inches] - 0.25) > 0.001 || box.paragraphs[1].listStyle != RDLListStyleUnspecified)
    XCTFail(@"%@", @"two steps in and one out should leave a quarter inch, and no list");
  [[ed valueForKey:@"window"] close];
}

// Style expressions cannot be shown as what they evaluate to, so they must not be read back off the display.
- (void)testStyleExpressionsSurviveTheEditor {
  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Signed";
  RDLParagraph *para = [[RDLParagraph alloc] init];
  para.style = [[RDLStyle alloc] init];
  para.style.expressions.textAlign = [RDLExpr expressionWithSource:@"=\"Center\""];
  RDLTextRun *label = [[RDLTextRun alloc] init];
  label.value = RDLV(@"Net ");
  RDLTextRun *amount = [[RDLTextRun alloc] init];
  amount.value = RDLV(@"=Fields!Net.Value");
  amount.style = [[RDLStyle alloc] init];
  amount.style.expressions.color =
      [RDLExpr expressionWithSource:@"=IIf(Fields!Net.Value < 0, \"Red\", \"Black\")"];
  [para.runs addObjectsFromArray:@[ label, amount ]];
  item.paragraphs = [NSMutableArray arrayWithObject:para];

  [RDLRichTextCodec applyAttributedString:[RDLRichTextCodec attributedStringForItem:item]
                                   toItem:item];
  RDLParagraph *back = [item.paragraphs firstObject];
  RDLTextRun *net = [back.runs lastObject];
  if (![[net.style.expressions.color source] hasPrefix:@"=IIf(Fields!Net.Value < 0"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the run's Color expression should come back: %@",
                                              [net.style.expressions.color source]]);
  if ([[back.runs firstObject] style] != nil && ![[[back.runs firstObject] style].expressions isEmpty])
    XCTFail(@"%@", @"the label next to it should not take its expression");
  if (![[back.style.expressions.textAlign source] isEqualToString:@"=\"Center\""])
    XCTFail(@"%@", @"the paragraph's TextAlign expression should come back");
}


- (void)testRunLabelsToolTipsLinksAndMarkupSurviveTheEditor {
  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Docs";
  RDLParagraph *para = [[RDLParagraph alloc] init];
  RDLTextRun *plain = [[RDLTextRun alloc] init];
  plain.value = RDLV(@"See ");
  RDLTextRun *linked = [[RDLTextRun alloc] init];
  linked.value = RDLV(@"the guide");
  linked.label = [RDLValue valueWithSource:@"Guide"];
  linked.toolTip = [RDLValue valueWithSource:@"=\"Opens the guide\""];
  linked.hyperlink = [RDLValue valueWithSource:@"https://example.com/docs"];
  linked.markupType = RDLMarkupTypeHTML;
  [para.runs addObjectsFromArray:@[ plain, linked ]];
  item.paragraphs = [NSMutableArray arrayWithObject:para];

  [RDLRichTextCodec applyAttributedString:[RDLRichTextCodec attributedStringForItem:item]
                                   toItem:item];
  NSArray<RDLTextRun *> *runs = [item.paragraphs.firstObject runs];
  RDLTextRun *back = [runs lastObject];
  if ([runs count] != 2 || ![back.value.source isEqualToString:@"the guide"] ||
      ![back.hyperlink.source isEqualToString:@"https://example.com/docs"] ||
      ![back.toolTip.source isEqualToString:@"=\"Opens the guide\""] ||
      ![back.label.source isEqualToString:@"Guide"] || back.markupType != RDLMarkupTypeHTML)
    XCTFail(@"%@", [NSString stringWithFormat:@"the run should keep its link, tooltip and label: "
                                              @"%lu runs, %@ %@ %@",
                                              (unsigned long)[runs count], back.hyperlink.source,
                                              back.toolTip.source, back.label.source]);
  if ([[runs firstObject] hasOwnProperties])
    XCTFail(@"%@", @"the plain run beside it should not take them");
}

@end
