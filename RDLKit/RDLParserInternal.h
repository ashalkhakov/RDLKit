/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the reader (RDLParser.m) and the writer (RDLWriter.m) share.
#import <Foundation/Foundation.h>
#import "RDLReport.h"
#import "RDLParser.h"

// nil for no element.
RDLValue *RDLValueFromElement(NSXMLElement *el);
void RDLChartKindToRDL(RDLChartType kind, RDLChartSubtype variant, NSString **type, NSString **subtype);
// Puts back foreign namespaces and elements that were kept from the file and not read.
void RDLPutBackPreserved(NSXMLElement *root, RDLReport *report);

@interface RDLWriter ()
- (NSXMLElement *)rootForReport:(RDLReport *)report;
@end
