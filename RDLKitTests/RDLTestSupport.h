/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
//
// What every RDLKit suite needs: the imports, the expectation helpers, and the
// fixtures more than one of them builds on.
#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>

// Xcode builds RDLKit as a framework and GNUstep builds it as a library in the
// tree beside this one, so the umbrella header is reached differently. The
// guard was around these two imports before the suites were split into files;
// splitting kept the imports and dropped the guard, which GNUstep noticed.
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

// Fixtures and helpers more than one suite uses. The ones only a single suite
// needs live in that suite's file, where they can be read beside what they
// serve.
RDLReport *RDLMiniInvoice(void);
double RDLAsNum(id v);
NSString *RDLLaidText(RDLLaidOutItem *it);
RDLReport *RDLGroupedJobs(void);
// A dataset whose fields are named differently from the columns they read --
// Region over TERRITORY, Amount over AMT -- bound through a real data source, the
// way a report from Report Builder over someone else's data is. Plus an
// undeclared column, Rep, that a report can still name directly.
RDLReport *RDLSalesWithRenamedColumns(void);
// Give a dataset built in code the data source a report on disk would have:
// its rows as an inline JSON document on the source, and the query that
// selects them. Fixtures used to rely on rows surviving a write inside
// CommandText, which is the query, not the data.
void RDLAttachInlineSource(RDLReport *report, RDLDataSet *dataSet, NSString *sourceName);
NSString *RDLSourceDirectory(void);
NSString *RDLFixturesDirectory(void);

// The base every suite here inherits. It exists for one line, and that line is
// load-bearing on GNUstep: nothing that touches a font may run before the
// shared application exists. Inherited rather than copied into each suite --
// there were five copies of it, and splitting the files lost six more.
// A value as a report file writes it: text, or an expression when it starts
// with "=". nil for empty text.
static inline RDLValue *RDLV(NSString *source) {
  return [RDLValue valueWithSource:source];
}

// A column of a table to build, everything said: what the tests' tables are
// made of.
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
