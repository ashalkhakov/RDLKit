/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Imports, expectation helpers and fixtures shared by the RDLKit suites.
#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>

// Xcode builds RDLKit as a framework, GNUstep as a library in the tree beside this one.
#if __has_include(<RDLKit/RDLKit.h>)
#import <RDLKit/RDLKit.h>
#else
#import "RDLKit.h"
#endif

@interface XCTestCase (RDLExpect)
- (void)expectText:(NSString *)expr scope:(RDLEvalScope *)s equals:(NSString *)want;
- (void)expectNumber:(NSString *)expr scope:(RDLEvalScope *)s equals:(double)want;
- (void)expectTrue:(NSString *)expr scope:(RDLEvalScope *)s;
- (NSData *)fixtureNamed:(NSString *)name;
@end

RDLReport *RDLMiniInvoice(void);
double RDLAsNum(id v);
NSString *RDLLaidText(RDLLaidOutItem *it);
RDLReport *RDLGroupedJobs(void);
// Fields named differently from the columns they read (Region over TERRITORY), plus an undeclared column, Rep.
RDLReport *RDLSalesWithRenamedColumns(void);
// Rows as an inline JSON document on the data source, as a report on disk has them.
void RDLAttachInlineSource(RDLReport *report, RDLDataSet *dataSet, NSString *sourceName);
NSString *RDLSourceDirectory(void);
NSString *RDLFixturesDirectory(void);

// Text, or an expression when it starts with "="; nil for empty text.
static inline RDLValue *RDLV(NSString *source) {
  return [RDLValue valueWithSource:source];
}

static inline RDLTablixColumnSpec *RDLTestColumn(CGFloat width, NSString *header, NSString *value,
                                                 NSString *aggregate, RDLTextAlign align,
                                                 RDLTablixColumnKind kind, NSString *report) {
  RDLTablixColumnSpec *spec = [RDLTablixColumnSpec columnWithHeader:header value:value width:width];
  spec.aggregate = aggregate;
  spec.align = align;
  spec.kind = kind;
  spec.report = report;
  return spec;
}

@interface RDLKitTestCase : XCTestCase
@end
