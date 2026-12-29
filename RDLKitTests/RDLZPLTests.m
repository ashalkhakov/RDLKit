/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Labels for Zebra printers. What prints is checked by eye and scanner; here, that the commands say what was meant.
#import "RDLTestSupport.h"
#import "RDLDotBitmap.h"

@interface RDLZPLTests : RDLKitTestCase
@end

@implementation RDLZPLTests

- (RDLReport *)labelOf:(NSString *)items {
  NSError *error = nil;
  RDLReport *report = [RDLParser
      reportFromXMLString:
          [NSString stringWithFormat:
                        @"<Report xmlns=\"http://schemas.microsoft.com/sqlserver/reporting/2010/01/reportdefinition\">"
                        @"<ReportSections><ReportSection><Body><Height>2in</Height><ReportItems>%@</ReportItems></Body>"
                        @"<Width>3in</Width><Page><PageHeight>2in</PageHeight><PageWidth>3in</PageWidth>"
                        @"<LeftMargin>0in</LeftMargin><RightMargin>0in</RightMargin><TopMargin>0in</TopMargin>"
                        @"<BottomMargin>0in</BottomMargin></Page></ReportSection></ReportSections></Report>",
                        items]
                    error:&error];
  XCTAssertNotNil(report, @"%@", error);
  return report;
}

- (NSString *)textbox:(NSString *)value style:(NSString *)style {
  return [NSString stringWithFormat:@"<Textbox Name=\"T\"><Top>0.5in</Top><Left>0.5in</Left><Width>2in</Width>"
                                    @"<Height>0.5in</Height><Value>%@</Value><Style>%@</Style></Textbox>",
                                    value, style];
}

- (NSString *)code:(NSString *)type of:(NSString *)value {
  return [NSString
      stringWithFormat:@"<CustomReportItem Name=\"C\"><Type>%@</Type><Top>0.5in</Top><Left>0.5in</Left><Width>2in"
                       @"</Width><Height>1in</Height><CustomProperties><CustomProperty><Name>Code</Name><Value>%@"
                       @"</Value></CustomProperty></CustomProperties></CustomReportItem>",
                       type, value];
}

- (NSString *)ZPLOf:(NSString *)items with:(void (^)(RDLZPLBackend *zpl))configure {
  RDLZPLBackend *zpl = (RDLZPLBackend *)[RDLGenerator backendNamed:@"ZPL"];
  XCTAssertTrue([zpl isKindOfClass:[RDLZPLBackend class]]);
  if (configure)
    configure(zpl);
  NSData *data = [RDLGenerator renderReport:[self labelOf:items] parameters:@{} usingBackend:zpl];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

- (NSString *)ZPLOf:(NSString *)items {
  return [self ZPLOf:items with:nil];
}

- (void)expect:(NSString *)part in:(NSString *)zpl {
  XCTAssertTrue([zpl rangeOfString:part].location != NSNotFound, @"no %@ in\n%@", part, zpl);
}

- (void)expectNo:(NSString *)part in:(NSString *)zpl {
  XCTAssertTrue([zpl rangeOfString:part].location == NSNotFound, @"%@ in\n%@", part, zpl);
}

- (void)testALabelIsAsLargeAsItsPage {
  NSString *zpl = [self ZPLOf:@""];
  XCTAssertTrue([zpl hasPrefix:@"^XA\n"] && [zpl hasSuffix:@"^XZ\n"], @"%@", zpl);
  [self expect:@"^PW609\n" in:zpl];
  [self expect:@"^LL406\n" in:zpl];
  zpl = [self ZPLOf:@"" with:^(RDLZPLBackend *b) { b.dotsPerInch = 300; }];
  [self expect:@"^PW900\n" in:zpl];
  XCTAssertEqualObjects([[RDLGenerator backendNamed:@"zpl"] pathExtension], @"zpl");
}

- (void)testReportsKnowTheyAreForALabelPrinter {
  [self expect:@"^FDZPL False^FS"
            in:[self ZPLOf:[self textbox:@"=Globals!RenderFormat.Name &amp; \" \" &amp; Globals!RenderFormat.IsInteractive"
                                   style:@""]]];
}

- (void)testTextIsThePrintersOwn {
  NSString *zpl = [self ZPLOf:[self textbox:@"Hello" style:@"<FontSize>12pt</FontSize>"]];
  // 12 pt of 203 dots an inch, from half an inch in.
  [self expect:@"^A0N,34^FDHello^FS" in:zpl];
  [self expect:@"^FT102," in:zpl];
  [self expectNo:@"^GF" in:zpl];
}

- (void)testFieldDataKeepsZPLsOwnCharacters {
  [self expect:@"^FH^FDa_5Eb_7Ec_5Fd\\e^FS" in:[self ZPLOf:[self textbox:@"a^b~c_d\\e" style:@""]]];
  // A block takes a backslash for a command, so such a text is placed by what was measured.
  NSString *zpl = [self ZPLOf:[self textbox:@"a\\&amp;b" style:@"<TextAlign>Center</TextAlign>"]];
  [self expect:@"^FDa\\&b^FS" in:zpl];
  [self expectNo:@"^FB" in:zpl];
}

- (void)testANonBreakingSpaceIsASpace {
  [self expect:@"^FD1 234^FS" in:[self ZPLOf:[self textbox:@"1\u202f234" style:@""]]];
}

- (void)testThePrinterPlacesWhatIsNotFlushLeft {
  // Centred on 1.5 in, half the label; flush with 2.5 in.
  [self expect:@"^FB609,1,0,C^FDMid^FS" in:[self ZPLOf:[self textbox:@"Mid" style:@"<TextAlign>Center</TextAlign>"]]];
  NSString *zpl = [self ZPLOf:[self textbox:@"End" style:@"<TextAlign>Right</TextAlign>"]];
  [self expect:@"^FT0," in:zpl];
  [self expect:@",1,0,R^FDEnd^FS" in:zpl];
}

- (void)testWhatThePrintersFontCannotSayIsAGraphic {
  for (NSString *item in @[
         [self textbox:@"Қазақстан" style:@""], [self textbox:@"Slanted" style:@"<FontStyle>Italic</FontStyle>"],
         [self textbox:@"Under" style:@"<TextDecoration>Underline</TextDecoration>"]
       ]) {
    NSString *zpl = [self ZPLOf:item];
    [self expect:@"^GFA," in:zpl];
    [self expectNo:@"^FD" in:zpl];
  }
  NSString *zpl = [self ZPLOf:[self textbox:@"Hello" style:@""] with:^(RDLZPLBackend *b) { b.textAsGraphics = YES; }];
  [self expect:@"^GFA," in:zpl];
  [self expectNo:@"^FD" in:zpl];
}

- (void)testAFontThePrinterHasIsNamed {
  void (^fonts)(RDLZPLBackend *) = ^(RDLZPLBackend *b) {
    b.printerFonts = @{ @"Arial" : @"E:ARIAL.TTF", @"Arial Bold" : @"E:ARIALBD.TTF" };
  };
  NSString *arial = @"<FontFamily>Arial</FontFamily><FontSize>12pt</FontSize>";
  [self expect:@"^A@N,34,34,E:ARIAL.TTF^FDҚазақ^FS" in:[self ZPLOf:[self textbox:@"Қазақ" style:arial] with:fonts]];
  NSString *bold = [arial stringByAppendingString:@"<FontWeight>Bold</FontWeight>"];
  [self expect:@"E:ARIALBD.TTF^FDHello^FS" in:[self ZPLOf:[self textbox:@"Hello" style:bold] with:fonts]];
  // Not said to have it.
  NSString *italic = [arial stringByAppendingString:@"<FontStyle>Italic</FontStyle>"];
  [self expect:@"^GFA," in:[self ZPLOf:[self textbox:@"Hello" style:italic] with:fonts]];
}

- (void)testTurnedTextIsTheFieldsRotation {
  [self expect:@"^A0R," in:[self ZPLOf:[self textbox:@"Down" style:@"<WritingMode>Vertical</WritingMode>"]]];
  [self expect:@"^A0B," in:[self ZPLOf:[self textbox:@"Up" style:@"<WritingMode>Rotate270</WritingMode>"]]];
}

- (void)testColoursAreBlackAndWhite {
  NSString *zpl = [self ZPLOf:[self textbox:@"Loud" style:@"<BackgroundColor>#202020</BackgroundColor><Color>White</Color>"]];
  [self expect:@"^FO102,102^GB406,101,101^FS" in:zpl];
  [self expect:@"^FR^FDLoud^FS" in:zpl];
  // Pale still prints; what the background hides does not.
  [self expect:@"^FDPale^FS" in:[self ZPLOf:[self textbox:@"Pale" style:@"<Color>#bbbbbb</Color>"]]];
  [self expectNo:@"Hidden" in:[self ZPLOf:[self textbox:@"Hidden" style:@"<Color>White</Color>"]]];
}

- (void)testABorderIsOneBoxAndALineARule {
  NSString *border = @"<Border><Style>Solid</Style><Width>1pt</Width></Border>";
  // Three dots, centred on the item's edge.
  [self expect:@"^FO101,101^GB409,104,3^FS" in:[self ZPLOf:[self textbox:@"" style:border]]];
  NSString *line = @"<Line Name=\"L\"><Top>1in</Top><Left>0.5in</Left><Width>2in</Width><Height>0in</Height><Style>"
                   @"<Border><Style>%@</Style><Width>2pt</Width></Border></Style></Line>";
  [self expect:@"^GB406,6,6^FS" in:[self ZPLOf:[NSString stringWithFormat:line, @"Solid"]]];
  NSString *dashed = [self ZPLOf:[NSString stringWithFormat:line, @"Dashed"]];
  // 144 pt of six and four.
  XCTAssertEqual([[dashed componentsSeparatedByString:@"^GB"] count] - 1, (NSUInteger)15, @"%@", dashed);
}

- (void)testAQRCodeIsThePrintersOwn {
  NSString *zpl = [self ZPLOf:[self code:@"QrCode" of:@"Склад_7"]];
  // 203 dots for 29 modules is seven each; four light ones before the code, which prints a dot below its origin.
  [self expect:@"^FO232,129^BY2,3,1^BQN,2,7^FH^FDMA,Склад_5F7^FS" in:zpl];
  [self expectNo:@"^GF" in:zpl];
}

- (void)testACode128HasThePatternsSymbols {
  [self expect:@"^BCN,203,N,N,N,N^FD>;12345678^FS" in:[self ZPLOf:[self code:@"BarCode128" of:@"12345678"]]];
  [self expect:@"^FH^FD>:A>01>5234567>6_5EB^FS" in:[self ZPLOf:[self code:@"BarCode128" of:@"A&gt;1234567^B"]]];
}

- (void)testCode39AndITF14AreThePrintersOwn {
  [self expect:@",2^B3N,N,203,N,N^FDAB-12^FS" in:[self ZPLOf:[self code:@"BarCode39" of:@"AB-12"]]];
  // Given the check digit its text leaves out.
  NSString *itf = [[self code:@"ITF-14" of:@"1234567890123"] stringByReplacingOccurrencesOfString:@"<Name>Code<"
                                                                                       withString:@"<Name>ITF14<"];
  [self expect:@",3^B2N,203,N,N,N^FD12345678901231^FS" in:[self ZPLOf:itf]];
}

// Whose size a printer would choose itself.
- (void)testOtherMatrixCodesAreGraphicsOfWholeDots {
  for (NSString *type in @[ @"DataMatrix", @"AztecCode", @"Pdf417" ]) {
    NSString *zpl = [self ZPLOf:[self code:type of:@"Matrix 7"]];
    [self expect:@"^GFA," in:zpl];
    [self expectNo:@"^B" in:zpl];
  }
}

- (void)testACodeOnBlackIsAGraphic {
  NSString *box = @"<Rectangle Name=\"R\"><Top>0in</Top><Left>0in</Left><Width>3in</Width><Height>2in</Height><Style>"
                  @"<BackgroundColor>Black</BackgroundColor></Style></Rectangle>";
  NSString *zpl = [self ZPLOf:[box stringByAppendingString:[self code:@"QrCode" of:@"x"]]];
  [self expectNo:@"^BQ" in:zpl];
}

// ZPL II's alternative data compression scheme, read back.
- (NSString *)rowsOfGraphic:(NSString *)field {
  NSArray<NSString *> *parts = [[field substringFromIndex:5] componentsSeparatedByString:@","];
  NSUInteger digits = (NSUInteger)[parts[2] integerValue] * 2;
  NSString *data = [[parts subarrayWithRange:NSMakeRange(3, [parts count] - 3)] componentsJoinedByString:@","];
  NSMutableArray<NSString *> *rows = [NSMutableArray array];
  NSMutableString *row = [NSMutableString string];
  NSUInteger times = 0;
  for (NSUInteger i = 0; i < [data length]; i++) {
    unichar c = [data characterAtIndex:i];
    if (c >= 'G' && c <= 'Y') {
      times += c - 'G' + 1;
    } else if (c >= 'g' && c <= 'z') {
      times += (NSUInteger)(c - 'g' + 1) * 20;
    } else if (c == ':') {
      [rows addObject:[rows lastObject]];
    } else {
      BOOL rest = c == ',' || c == '!';
      NSUInteger count = rest ? digits - [row length] : MAX(times, (NSUInteger)1);
      for (NSUInteger n = 0; n < count; n++)
        [row appendFormat:@"%C", (unichar)(c == ',' ? '0' : c == '!' ? 'F' : c)];
      times = 0;
    }
    if ([row length] == digits) {
      [rows addObject:[row copy]];
      [row setString:@""];
    }
  }
  XCTAssertEqual([row length], (NSUInteger)0);
  return [rows componentsJoinedByString:@"\n"];
}

- (void)testAGraphicReadsBackAsItsDots {
  const NSUInteger wide = 1700, high = 24;
  RDLDotBitmap *bitmap = [RDLDotBitmap bitmapOfColumns:NSMakeRange(100, wide)
                                                  rows:NSMakeRange(50, high)
                                           dotsPerInch:72
                                           blackGround:NO
                                                shades:NO
                                               drawing:^{
                                                 [[NSColor blackColor] set];
                                                 NSRectFill(NSMakeRect(103, 52, 1690, 3));
                                                 NSRectFill(NSMakeRect(700, 60, 5, 5));
                                                 NSRectFill(NSMakeRect(100, 70, 1700, 2));
                                               }];
  // A dot is a point here, so the drawing says where each is; the first row drawn is the third down.
  XCTAssertFalse([bitmap isDarkAtColumn:3 row:1]);
  XCTAssertTrue([bitmap isDarkAtColumn:3 row:2]);
  XCTAssertFalse([bitmap isDarkAtColumn:2 row:2]);
  XCTAssertTrue([bitmap isDarkAtColumn:604 row:14]);
  XCTAssertFalse([bitmap isDarkAtColumn:605 row:14]);
  NSMutableArray<NSString *> *want = [NSMutableArray array];
  for (NSUInteger y = 0; y < high; y++) {
    NSMutableString *row = [NSMutableString string];
    for (NSUInteger x = 0; x < (wide + 7) / 8 * 8; x += 4) {
      int digit = 0;
      for (NSUInteger bit = 0; bit < 4; bit++)
        digit = digit * 2 + ([bitmap isDarkAtColumn:x + bit row:y] ? 1 : 0);
      [row appendFormat:@"%X", digit];
    }
    [want addObject:row];
  }
  XCTAssertEqualObjects([self rowsOfGraphic:[bitmap ZPLGraphicField]], [want componentsJoinedByString:@"\n"]);
  NSUInteger column = 0, row = 0;
  RDLDotBitmap *trimmed = [bitmap trimmedToColumn:&column row:&row];
  XCTAssertEqual(row, (NSUInteger)2);
  XCTAssertEqual(trimmed.height, (NSUInteger)20);
  XCTAssertEqual(trimmed.width, wide);
}

// GNUstep once drew the letters of a bitmap upside down: an L's foot is at its bottom.
- (void)testLettersInAGraphicStandUpright {
  RDLStyle *style = [RDLStyle defaultStyle];
  style.fontSize = [RDLLength lengthFromString:@"40pt"];
  NSAttributedString *text = [RDLTextAttributes attributedStringForText:@"L" style:style scale:1];
  RDLDotBitmap *bitmap = [[RDLDotBitmap bitmapOfColumns:NSMakeRange(0, 80)
                                                   rows:NSMakeRange(0, 80)
                                            dotsPerInch:72
                                            blackGround:NO
                                                 shades:NO
                                                drawing:^{
                                                  NSRect r = NSMakeRect(5, 5, 70, 70);
                                                  [RDLTextAttributes drawText:text inTextRect:r clippedTo:r];
                                                }] trimmedToColumn:NULL row:NULL];
  XCTAssertNotNil(bitmap);
  NSUInteger (^dark)(NSUInteger) = ^NSUInteger(NSUInteger row) {
    NSUInteger n = 0;
    for (NSUInteger x = 0; x < bitmap.width; x++)
      n += [bitmap isDarkAtColumn:x row:row] ? 1 : 0;
    return n;
  };
  XCTAssertGreaterThan(dark(bitmap.height - 2), dark(bitmap.height / 2) * 2);
}

@end
