/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the reader (RDLParser.m) and the writer (RDLWriter.m) share.
#import <Foundation/Foundation.h>
#import "RDLReport.h"
#import "RDLParser.h"

// An element's text as a value: nil for no element.
RDLValue *RDLValueFromElement(NSXMLElement *el);
// A chart's kind and variant as RDL writes them, Type and Subtype.
void RDLChartKindToRDL(RDLChartType kind, RDLChartSubtype variant, NSString **type, NSString **subtype);
// What was kept from the file and not read -- foreign namespaces and elements
// -- put back into a root being written.
void RDLPutBackPreserved(NSXMLElement *root, RDLReport *report);

// The root a report is written as, before it is a document: the parser reads
// a report it was handed back through it.
@interface RDLWriter ()
- (NSXMLElement *)rootForReport:(RDLReport *)report;
@end
