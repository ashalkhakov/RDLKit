/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// QR and bar codes: the custom report items this kit draws.
#import "RDLTestSupport.h"

static const CGFloat kLabelPrinterDots = 203;

@interface RDLBarcodeTests : RDLKitTestCase
@end

@implementation RDLBarcodeTests

- (NSString *)labelWithItem:(NSString *)item {
  return [NSString
      stringWithFormat:@"<Report xmlns=\"http://schemas.microsoft.com/sqlserver/reporting/2010/01/reportdefinition\">"
                       @"<ReportParameters><ReportParameter Name=\"Place\"><DataType>String</DataType>"
                       @"<DefaultValue><Values><Value>LOC-7F3A21C4</Value></Values></DefaultValue></ReportParameter>"
                       @"</ReportParameters><ReportSections><ReportSection><Body><Height>3in</Height><ReportItems>%@"
                       @"</ReportItems></Body><Width>3in</Width><Page><PageHeight>3.5in</PageHeight><PageWidth>3in"
                       @"</PageWidth></Page></ReportSection></ReportSections></Report>",
                       item];
}

- (NSString *)codeOfType:(NSString *)type value:(NSString *)value extra:(NSString *)extra {
  return [NSString
      stringWithFormat:@"<CustomReportItem Name=\"Code\"><Type>%@</Type><Top>0.21in</Top><Left>0.33in</Left>"
                       @"<Width>1.5in</Width><Height>1.2in</Height><CustomProperties><CustomProperty><Name>Code</Name>"
                       @"<Value>%@</Value></CustomProperty>%@</CustomProperties></CustomReportItem>",
                       type, value, extra];
}

- (RDLReport *)reportOf:(NSString *)item {
  NSError *error = nil;
  RDLReport *report = [RDLParser reportFromXMLString:[self labelWithItem:item] error:&error];
  XCTAssertNotNil(report, @"%@", error);
  return report;
}

- (RDLLaidOutBarcode *)laidOutCodeOf:(RDLReport *)report {
  for (RDLLaidOutPage *page in [RDLGenerator pagesForReport:report parameters:@{}])
    for (RDLLaidOutItem *item in page.items)
      if ([item isKindOfClass:[RDLLaidOutBarcode class]])
        return (RDLLaidOutBarcode *)item;
  return nil;
}

- (NSString *)modulesOf:(RDLBarcodePattern *)pattern row:(NSInteger)row {
  NSMutableString *out = [NSMutableString string];
  for (NSInteger x = 0; x < pattern.columns; x++)
    [out appendString:[pattern isDarkAtColumn:x row:row] ? @"1" : @"0"];
  return out;
}

- (void)testCode128OfText {
  // Start B, A (33), check (104 + 33) mod 103 = 34, stop, between quiet zones of ten.
  NSString *want = @"0000000000" @"11010010000" @"10100011000" @"10001011000" @"1100011101011" @"0000000000";
  RDLBarcodePattern *a = [RDLBarcodePattern patternOfText:@"A" symbology:RDLBarcodeSymbologyCode128];
  XCTAssertEqualObjects([self modulesOf:a row:0], want);
  XCTAssertEqual(a.rows, (NSInteger)1);
}

- (void)testCode128PacksDigitsInPairs {
  NSInteger (^symbols)(NSString *) = ^NSInteger(NSString *text) {
    RDLBarcodePattern *p = [RDLBarcodePattern patternOfText:text symbology:RDLBarcodeSymbologyCode128];
    return (p.columns - 20 - 13) / 11;
  };
  // Start, the pairs and the check.
  XCTAssertEqual(symbols(@"123456"), (NSInteger)5);
  // Start C, 12, 34, to B, 5, check.
  XCTAssertEqual(symbols(@"12345"), (NSInteger)6);
  // Start B, A, B, to C, 12, 34, check.
  XCTAssertEqual(symbols(@"AB1234"), (NSInteger)7);
  // A run too short to repay the switch: start B, five characters, check.
  XCTAssertEqual(symbols(@"A123B"), (NSInteger)7);
  // Start B, A, 1, to C, 23, 45, 67, to B, B, check.
  XCTAssertEqual(symbols(@"A1234567B"), (NSInteger)10);
}

- (void)testWhatASymbologyCannotSay {
  XCTAssertNil([RDLBarcodePattern patternOfText:@"Склад" symbology:RDLBarcodeSymbologyCode128]);
  XCTAssertNil([RDLBarcodePattern patternOfText:@"" symbology:RDLBarcodeSymbologyCode128]);
  XCTAssertNil([RDLBarcodePattern patternOfText:@"" symbology:RDLBarcodeSymbologyQRCode]);
  XCTAssertNotNil([RDLBarcodePattern patternOfText:@"Склад" symbology:RDLBarcodeSymbologyQRCode]);
  NSString *endless = [@"" stringByPaddingToLength:3000 withString:@"x" startingAtIndex:0];
  XCTAssertNil([RDLBarcodePattern patternOfText:endless symbology:RDLBarcodeSymbologyQRCode]);
}

- (void)testQRCodeHasItsFindersAndQuietZone {
  RDLBarcodePattern *qr = [RDLBarcodePattern patternOfText:@"LOC-7F3A21C4" symbology:RDLBarcodeSymbologyQRCode];
  XCTAssertEqual(qr.columns, (NSInteger)(21 + 8), @"version 1 and four modules on each side");
  XCTAssertEqual(qr.rows, qr.columns);
  XCTAssertEqual([[self modulesOf:qr row:3] rangeOfString:@"1"].location, (NSUInteger)NSNotFound);
  XCTAssertTrue([[self modulesOf:qr row:4] hasPrefix:@"000011111110"]);
  XCTAssertTrue([[self modulesOf:qr row:4] hasSuffix:@"011111110000"]);
  XCTAssertTrue([[self modulesOf:qr row:24] hasPrefix:@"000011111110"]);
}

- (void)testModulesAreWholeDotsOfThePrinter {
  for (NSString *type in @[ @"QrCode", @"BarCode128" ]) {
    RDLReport *report = [self
        reportOf:[self codeOfType:type
                            value:@"=Parameters!Place.Value"
                            extra:@"<CustomProperty><Name>Resolution</Name><Value>203</Value></CustomProperty>"]];
    RDLLaidOutBarcode *code = [self laidOutCodeOf:report];
    NSArray<NSValue *> *rects = [code darkRects];
    XCTAssertGreaterThan([rects count], (NSUInteger)10);
    CGFloat narrowest = CGFLOAT_MAX;
    for (NSValue *v in rects) {
      NSRect r = [v rectValue];
      for (NSNumber *edge in @[ @(NSMinX(r)), @(NSMaxX(r)), @(NSMinY(r)), @(NSMaxY(r)) ]) {
        double dots = [edge doubleValue] * kLabelPrinterDots;
        XCTAssertEqualWithAccuracy(dots, round(dots), 0.03, @"%@: an edge between two dots", type);
      }
      // Short of the neighbouring dots, by more than the 1/256 pt a PDF's coordinates are rounded to.
      XCTAssertLessThan(NSMaxX(r) * kLabelPrinterDots, round(NSMaxX(r) * kLabelPrinterDots) - 0.011);
      XCTAssertGreaterThan(NSMinX(r) * kLabelPrinterDots, round(NSMinX(r) * kLabelPrinterDots) + 0.011);
      XCTAssertTrue(NSContainsRect(NSInsetRect(NSMakeRect(code.x, code.y, code.w, code.h), -0.005, -0.005), r));
      narrowest = MIN(narrowest, NSWidth(r) * kLabelPrinterDots);
    }
    // 1.2 in is 243 dots for 29 modules; 1.5 in is 304 for 11 a symbol.
    XCTAssertEqualWithAccuracy(narrowest, [type isEqualToString:@"QrCode"] ? 8 : 1, 0.05, @"%@", type);
  }
}

- (void)testACodeWithNoResolutionFillsItsBox {
  RDLBarcodePattern *bars = [RDLBarcodePattern patternOfText:@"A" symbology:RDLBarcodeSymbologyCode128];
  NSArray<NSValue *> *rects = [bars rectsInBox:NSMakeRect(1, 2, 66, 20) dotsPerUnit:0];
  XCTAssertEqualWithAccuracy(NSMinX([[rects firstObject] rectValue]), 1 + 10, 1e-6);
  XCTAssertEqualWithAccuracy(NSMaxX([[rects lastObject] rectValue]), 67 - 10, 1e-6);
  XCTAssertEqualWithAccuracy(NSHeight([[rects firstObject] rectValue]), 20, 1e-6);
}

- (void)testACodeIsReadAndWrittenBack {
  RDLReport *report = [self
      reportOf:[self codeOfType:@"QrCode"
                          value:@"=Parameters!Place.Value"
                          extra:@"<CustomProperty><Name>Resolution</Name><Value>300</Value></CustomProperty>"
                                @"<CustomProperty><Name>Vendor.Shade</Name><Value>7</Value></CustomProperty>"]];
  for (int pass = 0; pass < 2; pass++) {
    RDLBarcode *code = (RDLBarcode *)[report.body.items firstObject];
    XCTAssertTrue([code isKindOfClass:[RDLBarcode class]]);
    if (![code isKindOfClass:[RDLBarcode class]])
      return;
    XCTAssertEqual(code.symbology, RDLBarcodeSymbologyQRCode);
    XCTAssertEqualObjects(code.value.source, @"=Parameters!Place.Value");
    XCTAssertEqualObjects(code.resolution.source, @"300");
    XCTAssertEqualObjects(code.otherProperties,
                          (@[ [RDLCustomProperty propertyNamed:@"Vendor.Shade" value:[RDLValue valueWithSource:@"7"]] ]));
    XCTAssertEqualWithAccuracy(code.left, 0.33, 1e-4);
    XCTAssertEqualObjects(report.warnings ?: @[], @[], @"nothing about it is unsupported");
    report = [RDLParser reportFromXMLString:[RDLWriter XMLStringFromReport:report] error:NULL];
  }
}

- (void)testACodeThatCannotBeWrittenIsSaidOnThePage {
  RDLReport *report = [self reportOf:[self codeOfType:@"BarCode128" value:@"Склад" extra:@""]];
  XCTAssertNil([self laidOutCodeOf:report]);
  NSMutableArray<NSString *> *said = [NSMutableArray array];
  for (RDLLaidOutPage *page in [RDLGenerator pagesForReport:report parameters:@{}])
    for (RDLLaidOutItem *item in page.items)
      [said addObject:RDLLaidText(item) ?: @""];
  XCTAssertTrue([said containsObject:@"Error: 'Склад' cannot be written as BarCode128"], @"%@", said);
}

- (void)testCodesAreShapesInHTMLAndPDF {
  RDLReport *report = [self reportOf:[self codeOfType:@"QrCode" value:@"=Parameters!Place.Value" extra:@""]];
  NSArray<RDLLaidOutPage *> *pages = [RDLGenerator pagesForReport:report parameters:@{}];
  NSString *html = [RDLHTMLBackend HTMLStringForPages:pages title:@"Label"];
  XCTAssertTrue([html rangeOfString:@"data-kind=\"Barcode\""].location != NSNotFound);
  XCTAssertTrue([html rangeOfString:@"<path d=\"M"].location != NSNotFound);
  XCTAssertTrue([html rangeOfString:@"<img"].location == NSNotFound);
  NSData *pdf = [RDLGenerator PDFForReport:report parameters:@{}];
  NSData *image = [@"/Subtype /Image" dataUsingEncoding:NSASCIIStringEncoding];
  XCTAssertGreaterThan([pdf length], (NSUInteger)200);
  XCTAssertEqual([pdf rangeOfData:image options:0 range:NSMakeRange(0, [pdf length])].location, (NSUInteger)NSNotFound);
}

@end
