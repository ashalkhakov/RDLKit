/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <XCTest/XCTest.h>
#import "RDLKit.h"

// Documents becoming rows: JSON with a JSONPath, XML with an XPath, delimited or fixed-width text.
@interface RDLDataSourceTests : XCTestCase
@end

@implementation RDLDataSourceTests

- (RDLDataSet *)dataSetNamed:(NSString *)name query:(NSString *)query source:(NSString *)source {
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = name;
  ds.dataSourceName = source;
  ds.commandText = query;
  return ds;
}

- (NSData *)data:(NSString *)text {
  return [text dataUsingEncoding:NSUTF8StringEncoding];
}

#pragma mark - Providers

- (void)testJSONProviderReadsRowsAndKeepsNesting {
  NSString *json = @"{\"Order\":[{\"No\":\"A-1\",\"Total\":42,"
                    "\"Lines\":[{\"Item\":\"Bowl\"},{\"Item\":\"Cup\"}]}]}";
  RDLJSONDataProvider *provider = [[RDLJSONDataProvider alloc] init];
  NSError *err = nil;
  NSArray *rows = [provider rowsFromData:[self data:json]
                                 query:@"$.Order[*]"
                                 dataSet:[self dataSetNamed:@"Orders" query:@"$.Order[*]" source:@"S"]
                              properties:@{}
                                   error:&err];
  if ([rows count] != 1) {
    XCTFail(@"%@", [NSString stringWithFormat:@"rows: %@ (%@)", rows, err]);
    return;
  }
  if (![rows[0][@"No"] isEqualToString:@"A-1"])
    XCTFail(@"%@", @"the order's own fields should be fields of the row");
  // Nested regions and aggregates over Fields!Lines.Value read the nested structure.
  NSArray *lines = rows[0][@"Lines"];
  if ([lines count] != 2 || ![lines[0][@"Item"] isEqualToString:@"Bowl"])
    XCTFail(@"%@", @"the nested lines should have survived");

  NSArray *plain = [provider rowsFromData:[self data:@"[{\"A\":1},{\"A\":2}]"]
                                  query:@""
                                  dataSet:[self dataSetNamed:@"Plain" query:@"" source:@"S"]
                               properties:@{}
                                    error:NULL];
  if ([plain count] != 2)
    XCTFail(@"%@", @"an array of objects is the rows");

  if ([provider rowsFromData:[self data:@"{oops"]
                     query:@"$"
                     dataSet:[self dataSetNamed:@"Bad" query:@"$" source:@"S"]
                  properties:@{}
                       error:NULL] != nil)
    XCTFail(@"%@", @"unparseable JSON should fail rather than yield no rows");
}

- (void)testASourceHoldingBothReadsTheOneItNames {
  RDLReport *report = [RDLReport emptyReportNamed:@"Both"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Rows";
  source.dataProvider = @"JSON";
  [report.dataSources addObject:source];
  RDLDataSet *rows = [[RDLDataSet alloc] init];
  rows.name = @"Rows";
  rows.dataSourceName = @"Rows";
  rows.commandText = @"$[*]";
  [report.dataSets addObject:rows];
  NSString *kept = @"[{\"Name\":\"Kept\"}]";
  NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:@"RDLBoth.json"];
  [@"[{\"Name\":\"Read\"},{\"Name\":\"Also\"}]" writeToFile:file
                                                       atomically:YES
                                                         encoding:NSUTF8StringEncoding
                                                            error:NULL];
  NSDictionary *both = @{ @"jsondata" : kept, @"jsondoc" : file };
  NSString * (^bind)(RDLDocumentSource) = ^NSString *(RDLDocumentSource which) {
    source.connectString = RDLConnectionString(RDLPropertiesReading(both, RDLDataProviderKindJSON, which));
    RDLDataBinder *binder = [[RDLDataBinder alloc] initWithBaseURL:nil];
    [binder bindReport:report error:NULL];
    return [[rows.rows firstObject][@"Name"] description];
  };
  // What every older connect string meant.
  if (![bind(RDLDocumentSourceUnspecified) isEqualToString:@"Kept"])
    XCTFail(@"%@", @"with nothing said, the data kept in the report is what is read");
  if (![bind(RDLDocumentSourceEmbedded) isEqualToString:@"Kept"])
    XCTFail(@"%@", @"asked for the kept data, it should read the kept data");
  if (![bind(RDLDocumentSourceFile) isEqualToString:@"Read"] || [rows.rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"asked for the file, it should read the file: %@",
                                              rows.rows]);
  NSDictionary *back = RDLConnectionProperties(source.connectString);
  if (![back[@"jsondata"] isEqualToString:kept])
    XCTFail(@"%@", @"the kept data should survive reading the file");
  if (RDLDocumentSourceOfProperties(back, RDLDataProviderKindJSON) != RDLDocumentSourceFile)
    XCTFail(@"%@", @"and the string should still say which it reads");
  // A connect string written before the choice existed keeps its spelling.
  NSDictionary *fileOnly = RDLPropertiesReading(@{ @"jsondoc" : file }, RDLDataProviderKindJSON,
                                                RDLDocumentSourceEmbedded);
  if (RDLDocumentSourceOfProperties(fileOnly, RDLDataProviderKindJSON) != RDLDocumentSourceFile)
    XCTFail(@"%@", @"there is no kept data to read, so the file is what it reads");
  if (fileOnly[RDLConnectionUseKey] != nil ||
      ![RDLConnectionString(fileOnly) isEqualToString:[NSString stringWithFormat:@"jsondoc=%@", file]])
    XCTFail(@"a string with one document should stay as it was: %@", RDLConnectionString(fileOnly));
  [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
}

- (void)testXMLProviderReadsElementsAsRows {
  NSString *xml = @"<Orders>"
                   "<Order No=\"A-1\"><Customer>Vale</Customer>"
                   "<Line Item=\"Bowl\"/><Line Item=\"Cup\"/></Order>"
                   "<Order No=\"A-2\"><Customer>Reed</Customer><Line Item=\"Jug\"/></Order>"
                   "</Orders>";
  RDLXMLDataProvider *provider = [[RDLXMLDataProvider alloc] init];
  NSError *err = nil;
  NSArray *rows = [provider rowsFromData:[self data:xml]
                                 query:@"//Order"
                                 dataSet:[self dataSetNamed:@"Orders"
                                                      query:@"//Order"
                                                     source:@"S"]
                              properties:@{}
                                   error:&err];
  if ([rows count] != 2) {
    XCTFail(@"%@", [NSString stringWithFormat:@"rows: %@ (%@)", rows, err]);
    return;
  }
  if (![rows[0][@"No"] isEqualToString:@"A-1"] ||
      ![rows[0][@"Customer"] isEqualToString:@"Vale"])
    XCTFail(@"%@", [NSString stringWithFormat:@"first row: %@", rows[0]]);
  NSArray *lines = rows[0][@"Line"];
  if (![lines isKindOfClass:[NSArray class]] || [lines count] != 2 ||
      ![lines[0][@"Item"] isEqualToString:@"Bowl"])
    XCTFail(@"%@", [NSString stringWithFormat:@"nested lines: %@", rows[0][@"Line"]]);

  RDLDataSet *pathed = [self dataSetNamed:@"Orders" query:@"//Order" source:@"S"];
  NSMutableArray<RDLField *> *fields = [NSMutableArray array];
  for (NSString *path in @[ @"@No", @"Line[1]/@Item", @"Customer/text()" ]) {
    RDLField *f = [[RDLField alloc] init];
    f.name = path;
    f.dataField = path;
    [fields addObject:f];
  }
  pathed.fields = fields;
  NSArray *byPath = [provider rowsFromData:[self data:xml]
                                     query:@"//Order"
                                   dataSet:pathed
                                properties:@{}
                                     error:NULL];
  if (![byPath[0][@"@No"] isEqualToString:@"A-1"] ||
      ![byPath[0][@"Line[1]/@Item"] isEqualToString:@"Bowl"] ||
      ![byPath[0][@"Customer/text()"] isEqualToString:@"Vale"])
    XCTFail(@"%@", [NSString stringWithFormat:@"columns read by XPath: %@", byPath[0]]);
  if (![byPath[1][@"Customer"] isEqualToString:@"Reed"])
    XCTFail(@"%@", [NSString stringWithFormat:@"named columns as well: %@", byPath[1]]);

  NSArray *implied = [provider rowsFromData:[self data:xml]
                                    query:@""
                                    dataSet:[self dataSetNamed:@"Orders" query:@"" source:@"S"]
                                 properties:@{}
                                      error:NULL];
  if ([implied count] != 2)
    XCTFail(@"%@", @"without a query the root's element children are the rows");
}

- (void)testCSVProviderReadsDelimitedAndFixedWidth {
  RDLCSVDataProvider *provider = [[RDLCSVDataProvider alloc] init];
  RDLDataSet *ds = [self dataSetNamed:@"Rows" query:@"" source:@"S"];

  NSString *csv = @"Item,Qty,Note\nBowl,2,\"Blue, glazed\"\nCup,1,Plain\n";
  NSArray *rows = [provider rowsFromData:[self data:csv] query:ds.commandText dataSet:ds properties:@{} error:NULL];
  if ([rows count] != 2 || ![rows[0][@"Note"] isEqualToString:@"Blue, glazed"] ||
      ![rows[1][@"Item"] isEqualToString:@"Cup"])
    XCTFail(@"%@", [NSString stringWithFormat:@"csv rows: %@", rows]);

  // Named, because nobody can type a tab into a connect string.
  NSString *tsv = @"Item\tQty\nBowl\t2\n";
  NSArray *tabbed = [provider rowsFromData:[self data:tsv]
                                   query:ds.commandText
                                   dataSet:ds
                                properties:@{@"delimiter" : @"Tab"}
                                     error:NULL];
  if ([tabbed count] != 1 || ![tabbed[0][@"Qty"] isEqualToString:@"2"])
    XCTFail(@"%@", [NSString stringWithFormat:@"tab-separated: %@", tabbed]);

  // Columns named for their position, which the designer shows as field names.
  NSArray *headerless = [provider rowsFromData:[self data:@"Bowl,2\nCup,1\n"]
                                       query:ds.commandText
                                       dataSet:ds
                                    properties:@{@"hasheaders" : @"false"}
                                         error:NULL];
  if ([headerless count] != 2 || ![headerless[0][@"Column1"] isEqualToString:@"Bowl"])
    XCTFail(@"%@", [NSString stringWithFormat:@"headerless: %@", headerless]);

  NSArray *fixed = [provider rowsFromData:[self data:@"Item      Qty\nBowl      2  \n"]
                                  query:ds.commandText
                                  dataSet:ds
                               properties:@{@"widths" : @"10,3"}
                                    error:NULL];
  if ([fixed count] != 1 || ![fixed[0][@"Item"] isEqualToString:@"Bowl"] ||
      ![fixed[0][@"Qty"] isEqualToString:@"2"])
    XCTFail(@"%@", [NSString stringWithFormat:@"fixed width: %@", fixed]);
}

#pragma mark - Binding a whole report

- (RDLReport *)reportWithProvider:(NSString *)provider connect:(NSString *)connect
                            query:(NSString *)query {
  RDLReport *r = [RDLReport emptyReportNamed:@"Bound"];
  RDLDataSource *src = [[RDLDataSource alloc] init];
  src.name = @"Docs";
  src.dataProvider = provider;
  src.connectString = connect;
  [r.dataSources removeAllObjects];
  [r.dataSources addObject:src];
  [r.dataSets addObject:[self dataSetNamed:@"Rows" query:query source:@"Docs"]];
  return r;
}

- (void)testBinderFillsDatasetsFromTheReportsOwnSources {
  RDLReport *inlineJSON = [self reportWithProvider:@"JSON"
                                           connect:@"jsondata={\"Row\":[{\"A\":1},{\"A\":2}]}"
                                             query:@"$.Row[*]"];
  RDLDataBinder *binder = [[RDLDataBinder alloc] initWithBaseURL:nil];
  NSError *err = nil;
  if (![binder bindReport:inlineJSON error:&err])
    XCTFail(@"%@", [NSString stringWithFormat:@"inline JSON did not bind: %@", err]);
  RDLDataSet *ds = [inlineJSON dataSetNamed:@"Rows"];
  if ([ds.rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"rows: %@", ds.rows]);
  if ([[ds fieldNames] count] != 1 || ![[ds fieldNames][0] isEqualToString:@"A"])
    XCTFail(@"%@", [NSString stringWithFormat:@"fields: %@", [ds fieldNames]]);

  NSString *dir = NSTemporaryDirectory();
  NSString *file = [dir stringByAppendingPathComponent:@"rdlkit-rows.csv"];
  [@"Qty,Item,Colour\n2,Bowl,Blue\n1,Cup,Green\n" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding
                                                      error:NULL];
  RDLReport *csv = [self reportWithProvider:@"CSV" connect:@"rdlkit-rows.csv" query:@""];
  RDLDataBinder *relative =
      [[RDLDataBinder alloc] initWithBaseURL:[NSURL fileURLWithPath:dir isDirectory:YES]];
  if (![relative bindReport:csv error:&err])
    XCTFail(@"%@", [NSString stringWithFormat:@"csv did not bind: %@", err]);
  if ([[csv dataSetNamed:@"Rows"].rows count] != 2)
    XCTFail(@"%@", @"the csv file should have supplied two rows");
  // A row is a dictionary: its key order differs between macOS and GNUstep.
  XCTAssertEqualObjects([[csv dataSetNamed:@"Rows"] fieldNames], (@[ @"Qty", @"Item", @"Colour" ]));
  [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];

  // A report may have come from anywhere.
  RDLReport *remote = [self reportWithProvider:@"JSON"
                                       connect:@"jsondoc=https://example.com/rows.json"
                                         query:@"$[*]"];
  RDLDataBinder *careful = [[RDLDataBinder alloc] initWithBaseURL:nil];
  if ([careful bindReport:remote error:NULL])
    XCTFail(@"%@", @"a remote document should not be fetched by default");
  if ([careful.notes count] != 1)
    XCTFail(@"%@", [NSString stringWithFormat:@"notes: %@", careful.notes]);

  // Its rows may be supplied in code, as a host binds its own data.
  RDLReport *unknown = [self reportWithProvider:@"SQL" connect:@"server=..." query:@"SELECT 1"];
  RDLDataSet *supplied = [unknown dataSetNamed:@"Rows"];
  supplied.rows = @[ @{@"A" : @1} ];
  RDLDataBinder *skipping = [[RDLDataBinder alloc] initWithBaseURL:nil];
  if (![skipping bindReport:unknown error:NULL])
    XCTFail(@"%@", @"a report with nothing to bind is not a failure");
  if ([supplied.rows count] != 1)
    XCTFail(@"%@", @"rows supplied in code should have been left alone");
}

- (void)testConnectionStringsAreReadIntoTheirParts {
  NSDictionary *json = RDLConnectionProperties(@"jsondoc=films.json");
  if (![json[@"jsondoc"] isEqualToString:@"films.json"])
    XCTFail(@"%@", [NSString stringWithFormat:@"jsondoc: %@", json]);
  NSDictionary *csv = RDLConnectionProperties(@"data.csv;HasHeaders=true;Delimiter=Tab");
  if (![csv[@""] isEqualToString:@"data.csv"] || ![csv[@"hasheaders"] isEqualToString:@"true"] ||
      ![csv[@"delimiter"] isEqualToString:@"Tab"])
    XCTFail(@"%@", [NSString stringWithFormat:@"csv properties: %@", csv]);
  if (RDLDataProviderKindFromString(@"json") != RDLDataProviderKindJSON ||
      RDLDataProviderKindFromString(@"XML") != RDLDataProviderKindXML ||
      RDLDataProviderKindFromString(@"Oracle") != RDLDataProviderKindUnspecified)
    XCTFail(@"%@", @"provider names are matched whatever their case, and only ours are known");
}

// A name survives a copied item, an undone removal and a missing source; this catches the last.
- (void)testADatasetNamingAMissingSourceIsReported {
  RDLReport *r = [self reportWithProvider:@"JSON" connect:@"jsondata=[]" query:@"$[*]"];
  if ([[RDLChecker checkReport:r] count] != 0)
    XCTFail(@"%@", @"a dataset naming a source the report has is fine");

  [r dataSetNamed:@"Rows"].dataSourceName = @"Gone";
  BOOL reported = NO;
  for (RDLDiagnostic *d in [RDLChecker checkReport:r])
    if ([d.rule isEqualToString:@"unknown-data-source"])
      reported = YES;
  if (!reported)
    XCTFail(@"%@", @"a dangling data source name should be reported");

  // A dataset whose rows are supplied in code.
  [r dataSetNamed:@"Rows"].dataSourceName = @"";
  for (RDLDiagnostic *d in [RDLChecker checkReport:r])
    if ([d.rule isEqualToString:@"unknown-data-source"])
      XCTFail(@"%@", @"a dataset with no source named is not a broken link");

  RDLReport *elsewhere = [RDLParser reportFromXMLString:[RDLWriter XMLStringFromReport:r]
                                                  error:NULL];
  [r dataSetNamed:@"Rows"].dataSourceName = @"Docs";
  RDLReport *carried = [RDLParser reportFromXMLString:[RDLWriter XMLStringFromReport:r]
                                                error:NULL];
  if (![[carried dataSetNamed:@"Rows"].dataSourceName isEqualToString:@"Docs"])
    XCTFail(@"%@", @"the link is a name, and a name is what is written and read");
  if ([elsewhere dataSetNamed:@"Rows"] == nil)
    XCTFail(@"%@", @"the dataset should have survived the round trip either way");
}

// The name is what gets written, so no pointer may disagree with it.
- (void)testTheResolvedDataSourcePointerAgreesWithTheName {
  RDLReport *r = [self reportWithProvider:@"JSON" connect:@"jsondata=[]" query:@"$[*]"];
  RDLDataSet *ds = [r dataSetNamed:@"Rows"];
  RDLDataSource *docs = [r dataSourceNamed:@"Docs"];

  if (ds.dataSource != nil)
    XCTFail(@"%@", @"the pointer is filled in by resolving, not by wishing");
  [r resolveDataSources];
  if (ds.dataSource != docs)
    XCTFail(@"%@", @"resolving should point the dataset at the source it names");

  RDLDataSource *other = [[RDLDataSource alloc] init];
  other.name = @"Other";
  other.dataProvider = @"CSV";
  [r.dataSources addObject:other];
  ds.dataSource = other;
  if (![ds.dataSourceName isEqualToString:@"Other"])
    XCTFail(@"%@", [NSString stringWithFormat:@"name after pointing elsewhere: %@",
                                              ds.dataSourceName]);

  ds.dataSourceName = @"Docs";
  if (ds.dataSource != nil)
    XCTFail(@"%@", @"a pointer that disagrees with the name is a lie");
  [r resolveDataSources];
  if (ds.dataSource != docs)
    XCTFail(@"%@", @"and resolving puts it back");
  ds.dataSourceName = @"Docs";
  if (ds.dataSource != docs)
    XCTFail(@"%@", @"the same name is not a change");

  // The name stays: it is what gets written and what an undone removal restores.
  [r.dataSources removeObject:docs];
  [r resolveDataSources];
  if (ds.dataSource != nil || ![ds.dataSourceName isEqualToString:@"Docs"])
    XCTFail(@"%@", @"a removed source leaves the name behind and no pointer");
  [r.dataSources addObject:docs];
  [r resolveDataSources];
  if (ds.dataSource != docs)
    XCTFail(@"%@", @"putting the source back reconnects the dataset");

  RDLReport *parsed = [RDLParser reportFromXMLString:[RDLWriter XMLStringFromReport:r] error:NULL];
  RDLDataSet *parsedSet = [parsed dataSetNamed:@"Rows"];
  if (parsedSet.dataSource == nil ||
      ![parsedSet.dataSource.name isEqualToString:parsedSet.dataSourceName])
    XCTFail(@"%@", @"a report read from a file arrives with its links resolved");
  RDLReport *fresh = [self reportWithProvider:@"JSON"
                                      connect:@"jsondata=[{\"A\":1}]"
                                        query:@"$[*]"];
  if (![[[RDLDataBinder alloc] init] bindReport:fresh error:NULL] ||
      [[fresh dataSetNamed:@"Rows"].rows count] != 1)
    XCTFail(@"%@", @"binding should resolve the link itself");
  if ([fresh dataSetNamed:@"Rows"].dataSource == nil)
    XCTFail(@"%@", @"and leave it resolved");
}

- (void)testFieldTypesAreReadOffTheValues {
  NSString *json = @"{\"Row\":["
                    "{\"Name\":\"Bowl\",\"Qty\":12,\"Kg\":38.5,\"Fragile\":true,"
                    "\"Fired\":\"2026-06-03\",\"Note\":\"first\",\"Code\":\"007\","
                    "\"Mixed\":1,\"Empty\":null,\"Lines\":[{\"A\":1}]},"
                    "{\"Name\":\"Cup\",\"Qty\":7,\"Kg\":2,\"Fragile\":false,"
                    "\"Fired\":\"2026-06-05\",\"Note\":null,\"Code\":\"012\","
                    "\"Mixed\":\"two\",\"Empty\":null,\"Lines\":[]}]}";
  RDLReport *r = [self reportWithProvider:@"JSON"
                                  connect:[NSString stringWithFormat:@"jsondata=%@", json]
                                    query:@"$.Row[*]"];
  [r dataSetNamed:@"Rows"].fields = @[];
  if (![[[RDLDataBinder alloc] init] bindReport:r error:NULL]) {
    XCTFail(@"%@", @"the document should have bound");
    return;
  }
  NSMutableDictionary *types = [NSMutableDictionary dictionary];
  for (RDLField *f in [r dataSetNamed:@"Rows"].fields)
    types[f.name] = RDLStringFromFieldDataType(f.dataType) ?: @"";

  NSDictionary *expected = @{
    @"Name" : @"String",
    @"Qty" : @"Integer",
    @"Kg" : @"Float",
    @"Fragile" : @"Boolean",
    @"Fired" : @"DateTime",
    @"Note" : @"String",
    // "007" is a code, not seven.
    @"Code" : @"String",
    @"Mixed" : @"String"
  };
  for (NSString *name in expected)
    if (![types[name] isEqualToString:expected[name]])
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ came out as '%@', expected %@", name,
                                                types[name], expected[name]]);
  // Unknown in RDL.
  if ([types[@"Empty"] length] != 0 || [types[@"Lines"] length] != 0)
    XCTFail(@"%@", [NSString stringWithFormat:@"Empty: '%@', Lines: '%@'", types[@"Empty"],
                                              types[@"Lines"]]);

  // A CSV of digits is not silently made numeric.
  NSString *dir = NSTemporaryDirectory();
  NSString *file = [dir stringByAppendingPathComponent:@"rdlkit-types.csv"];
  [@"Item,Qty\nBowl,12\nCup,7\n" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding
                                          error:NULL];
  RDLReport *csv = [self reportWithProvider:@"CSV" connect:@"rdlkit-types.csv" query:@""];
  [csv dataSetNamed:@"Rows"].fields = @[];
  RDLDataBinder *binder =
      [[RDLDataBinder alloc] initWithBaseURL:[NSURL fileURLWithPath:dir isDirectory:YES]];
  [binder bindReport:csv error:NULL];
  for (RDLField *f in [csv dataSetNamed:@"Rows"].fields)
    if (f.dataType != RDLFieldDataTypeString)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ in a CSV came out as %@", f.name,
                                                RDLStringFromFieldDataType(f.dataType)]);
  [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
}

- (void)testReadingFillsInTypesThatWereNotDeclared {
  RDLReport *r = [self reportWithProvider:@"JSON"
                                  connect:@"jsondata={\"Row\":[{\"Qty\":12,\"Note\":\"a\"},"
                                          @"{\"Qty\":7,\"Note\":\"b\"}]}"
                                    query:@"$.Row[*]"];
  RDLDataSet *ds = [r dataSetNamed:@"Rows"];
  [ds setFieldNames:@[ @"Qty", @"Note" ]];
  [[ds fields] lastObject].dataType = RDLFieldDataTypeString;

  if (![[[RDLDataBinder alloc] init] bindReport:r error:NULL]) {
    XCTFail(@"%@", @"the document should have bound");
    return;
  }
  RDLField *qty = [[ds fields] firstObject];
  RDLField *note = [[ds fields] lastObject];
  if (qty.dataType != RDLFieldDataTypeInteger)
    XCTFail(@"%@", [NSString stringWithFormat:@"Qty came out as %@",
                                              RDLStringFromFieldDataType(qty.dataType)]);
  if (note.dataType != RDLFieldDataTypeString)
    XCTFail(@"%@", @"a declared type is the report's own and stays");
  if (![[ds fieldNames] isEqualToArray:@[ @"Qty", @"Note" ]])
    XCTFail(@"%@", [NSString stringWithFormat:@"fields: %@", [ds fieldNames]]);
}

// As .NET's DbConnectionStringBuilder reads and writes them.
- (void)testConnectStringsAreQuotedAsDotNetQuotesThem {
  NSDictionary *read =
      RDLConnectionProperties(@"jsondata='{\"Note\":\"one; two\"}'; Delimiter = \"a \"\"b\"\";c\" ;Odd==Key=1;data.csv");
  NSDictionary *want = @{ @"jsondata" : @"{\"Note\":\"one; two\"}", @"delimiter" : @"a \"b\";c", @"odd=key" : @"1", @"" : @"data.csv" };
  if (![read isEqual:want])
    XCTFail(@"%@", [NSString stringWithFormat:@"read %@, want %@", read, want]);
  if (![RDLConnectionProperties(@"jsondata={\"A\":\"x\"}")[@"jsondata"] isEqualToString:@"{\"A\":\"x\"}"])
    XCTFail(@"%@", @"a value that only contains quotes is read as it is written");
  NSArray<NSDictionary *> *written = @[
    @{ @"jsondata" : @"{\"Note\":\"one; two\"}" }, @{ @"delimiter" : @"a \"b\";c'd" }, @{ @"data" : @"Item,Qty\nBowl,2" },
    @{ @"" : @"my;file.csv", @"hasheaders" : @"true" }, @{ @"odd=key" : @"1" }, @{ @"jsondata" : @"{\"A\":\"x\"}" }
  ];
  for (NSDictionary *properties in written) {
    NSString *line = RDLConnectionString(properties);
    if (![RDLConnectionProperties(line) isEqual:properties])
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ written as %@ reads back as %@", properties, line,
                                                RDLConnectionProperties(line)]);
  }
  if (![RDLConnectionString(@{ @"jsondata" : @"{\"Note\":\"one; two\"}" }) isEqualToString:@"jsondata='{\"Note\":\"one; two\"}'"] ||
      ![RDLConnectionString(@{ @"jsondata" : @"{\"A\":\"x\"}" }) isEqualToString:@"jsondata={\"A\":\"x\"}"])
    XCTFail(@"%@", @"a value is quoted when it needs to be, in ' when it holds a \", and otherwise left alone");
}

// Report Builder writes a delimited-text source's provider as Text.
- (void)testATextSourceBindsAsCSV {
  RDLReport *report = [RDLReport emptyReportNamed:@"Flat"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Flat";
  source.dataProvider = @"Text";
  source.connectString = RDLConnectionString(@{ @"data" : @"Item,Qty\nBowl,2\nCup,1" });
  [report.dataSources addObject:source];
  RDLDataSet *ds = [self dataSetNamed:@"Rows" query:nil source:@"Flat"];
  [report.dataSets addObject:ds];
  RDLDataBinder *binder = [[RDLDataBinder alloc] init];
  if (![binder bindReport:report error:NULL] || [ds.rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"a Text source should bind as CSV: %@ %@", ds.rows, binder.notes]);
}

// Web documents get the query parameters as their query string, as SSRS's XML data extension does.
- (void)testDataSourcesAreEvaluatedWithTheParameters {
  RDLReport *report = [RDLReport emptyReportNamed:@"Evaluated"];
  RDLDataSource *people = [[RDLDataSource alloc] init];
  people.name = @"People";
  people.dataProvider = @"JSON";
  people.connectString = RDLConnectionString(@{
    @"jsondata" : @"{\"Rows\":[{\"Region\":\"N\",\"Name\":\"Ann\"},{\"Region\":\"S\",\"Name\":\"Bo\"},{\"Region\":\"S\",\"Name\":\"Cy\"}]}"
  });
  RDLDataSource *given = [[RDLDataSource alloc] init];
  given.name = @"Given";
  given.dataProvider = @"JSON";
  given.connectString = @"=\"jsondata=\" & Parameters!Doc.Value";
  [report.dataSources addObjectsFromArray:@[ people, given ]];
  RDLDataSet *rows = [self dataSetNamed:@"Rows"
                                  query:@"=\"$.Rows[?(@.Region=='\" & Parameters!Region.Value & \"')]\""
                                 source:@"People"];
  RDLDataSet *docs = [self dataSetNamed:@"Docs" query:nil source:@"Given"];
  [report.dataSets addObjectsFromArray:@[ rows, docs ]];
  RDLParameter * (^parameter)(NSString *, NSString *) = ^RDLParameter *(NSString *name, NSString *byDefault) {
    RDLParameter *p = [[RDLParameter alloc] init];
    p.name = name;
    p.prompt = name;
    p.dataType = RDLParameterDataTypeString;
    p.defaultValue = byDefault ? [RDLValue literal:byDefault] : nil;
    [report.parameters addObject:p];
    return p;
  };
  parameter(@"Region", @"S");
  RDLParameter *name = parameter(@"Name", nil);
  name.validValuesReference = [[RDLDataSetReference alloc] init];
  name.validValuesReference.dataSetName = @"Rows";
  name.validValuesReference.valueField = @"Name";
  parameter(@"Doc", @"[{\"X\":1}]");

  RDLDataBinder *binder = [[RDLDataBinder alloc] init];
  [binder bindReport:report error:NULL];
  if (rows.rows != nil || docs.rows != nil)
    XCTFail(@"%@", @"the static bind should leave a dataset that reads parameters to the evaluation");
  RDLDataEvaluation *evaluation = [[RDLDataEvaluation alloc] initWithReport:report binder:binder];
  NSArray<NSString *> * (^labels)(RDLParameterValues *) = ^NSArray<NSString *> *(RDLParameterValues *values) {
    NSMutableArray *out = [NSMutableArray array];
    for (RDLParameterChoice *choice in [values valueNamed:@"Name"].validValues)
      [out addObject:choice.label ?: @""];
    return out;
  };
  RDLParameterValues *north = [evaluation evaluateWithParameters:@{ @"Region" : @"N" } environment:nil];
  if (![labels(north) isEqual:@[ @"Ann" ]] || [rows.rows count] != 1 || [docs.rows count] != 1)
    XCTFail(@"%@", [NSString stringWithFormat:@"for N: %@, %lu rows, %lu documents, %@", labels(north),
                                              (unsigned long)[rows.rows count], (unsigned long)[docs.rows count], evaluation.notes]);
  RDLParameterValues *south =
      [evaluation evaluateWithParameters:@{ @"Region" : @"S", @"Doc" : @"[{\"X\":1},{\"X\":2}]" } environment:nil];
  if (![labels(south) isEqual:(@[ @"Bo", @"Cy" ])] || [rows.rows count] != 2 || [docs.rows count] != 2 || [evaluation.notes count])
    XCTFail(@"%@", [NSString stringWithFormat:@"for S: %@, %lu rows, %lu documents, %@", labels(south),
                                              (unsigned long)[rows.rows count], (unsigned long)[docs.rows count], evaluation.notes]);

  NSURL *web = RDLURLAddingQueryItems([NSURL URLWithString:@"https://example.com/feed?format=json"], @[
    [NSURLQueryItem queryItemWithName:@"Region" value:@"S"], [NSURLQueryItem queryItemWithName:@"Top" value:@"10"]
  ]);
  if (![[web absoluteString] isEqualToString:@"https://example.com/feed?format=json&Region=S&Top=10"])
    XCTFail(@"%@", [NSString stringWithFormat:@"query parameters should follow the query string: %@", web]);
}

#pragma mark - Localized text

- (NSURL *)stringsFolder:(NSDictionary<NSString *, NSString *> *)filesByLocalization table:(NSString *)table {
  NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
  for (NSString *localization in filesByLocalization) {
    NSString *lproj = [folder stringByAppendingPathComponent:[localization stringByAppendingPathExtension:@"lproj"]];
    [[NSFileManager defaultManager] createDirectoryAtPath:lproj withIntermediateDirectories:YES attributes:nil error:NULL];
    [filesByLocalization[localization] writeToFile:[lproj stringByAppendingPathComponent:[table stringByAppendingPathExtension:@"strings"]]
                                        atomically:YES
                                          encoding:NSUTF8StringEncoding
                                             error:NULL];
  }
  return [NSURL fileURLWithPath:folder isDirectory:YES];
}

- (void)testAStringTableFallsBackKeyByKey {
  NSURL *folder = [self stringsFolder:@{
    @"en" : @"\"Title\" = \"Invoice\";\n\"Total\" = \"Total\";\n\"Due\" = \"Due\";\n",
    @"fr" : @"/* French */\n\"Title\" = \"Facture\";\n\"Total\" = \"Total TTC\";\n",
    @"fr_CA" : @"\"Title\" = \"Facture (Canada)\";\n",
  } table:@"Report"];
  NSError *err = nil;
  RDLStringTable *table = [RDLStringTable stringTableNamed:@"Report" inDirectory:folder error:&err];
  if (table == nil) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the table should load: %@", err]);
    return;
  }
  NSDictionary *canada = [table stringsForLanguage:@"fr-CA"];
  if (![canada isEqual:(@{ @"Title" : @"Facture (Canada)", @"Total" : @"Total TTC", @"Due" : @"Due" })])
    XCTFail(@"%@", [NSString stringWithFormat:@"fr-CA, then fr, then en, key by key: %@", canada]);
  if (![[table stringForKey:@"Title" language:@"fr-BE"] isEqualToString:@"Facture"])
    XCTFail(@"%@", @"fr-BE has no table of its own and should read fr's");
  if (![[table stringForKey:@"Title" language:@"de-DE"] isEqualToString:@"Invoice"])
    XCTFail(@"%@", @"a language with no table should read the development language's");
  if (![[table stringForKey:@"Title" language:nil] isEqualToString:@"Invoice"])
    XCTFail(@"%@", @"no language should read the development language's");
  if ([table stringForKey:@"Nowhere" language:@"fr"] != nil)
    XCTFail(@"%@", @"a key no table has should be nil");
  NSArray *rows = [table rowsForLanguage:@"fr"];
  if (![rows isEqual:(@[
        @{ @"Key" : @"Due", @"Value" : @"Due" }, @{ @"Key" : @"Title", @"Value" : @"Facture" },
        @{ @"Key" : @"Total", @"Value" : @"Total TTC" }
      ])])
    XCTFail(@"%@", [NSString stringWithFormat:@"the dataset's rows, by key: %@", rows]);
  if ([RDLStringTable stringTableNamed:@"Missing" inDirectory:folder error:&err] != nil || err == nil)
    XCTFail(@"%@", @"a table no localization has should be an error");
}

- (void)testAStringsFileIsReadInItsOwnEncoding {
  NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
  NSString *text = @"\"Title\" = \"Notes à part\";\n";
  NSMutableData *withMark = [NSMutableData dataWithBytes:"\xEF\xBB\xBF" length:3];
  [withMark appendData:[text dataUsingEncoding:NSUTF8StringEncoding]];
  NSMutableData *utf16 = [NSMutableData dataWithBytes:"\xFF\xFE" length:2];
  [utf16 appendData:[text dataUsingEncoding:NSUTF16LittleEndianStringEncoding]];
  NSDictionary<NSString *, NSData *> *files = @{
    @"fr" : [text dataUsingEncoding:NSUTF8StringEncoding],
    @"de" : withMark,
    @"it" : utf16,
  };
  for (NSString *language in files) {
    NSString *lproj = [folder stringByAppendingPathComponent:[language stringByAppendingPathExtension:@"lproj"]];
    [[NSFileManager defaultManager] createDirectoryAtPath:lproj withIntermediateDirectories:YES attributes:nil error:NULL];
    [files[language] writeToFile:[lproj stringByAppendingPathComponent:@"Report.strings"] atomically:YES];
  }
  NSError *err = nil;
  RDLStringTable *table = [RDLStringTable stringTableNamed:@"Report" inDirectory:[NSURL fileURLWithPath:folder]
                                                     error:&err];
  for (NSString *language in files) {
    NSString *read = [table stringForKey:@"Title" language:language];
    if (![read isEqualToString:@"Notes à part"])
      XCTFail(@"%@", [NSString stringWithFormat:@"%@'s file should read as written: %@ (%@)", language, read, err]);
  }
}

- (void)testAReportReadsItsTextForTheReader {
  NSURL *folder = [self stringsFolder:@{
    @"en" : @"\"Title\" = \"Invoice\";\n",
    @"fr" : @"\"Title\" = \"Facture\";\n",
  } table:@"Localizable"];
  RDLReport *report = [RDLReport emptyReportNamed:@"Localized"];
  RDLDataSet *strings = [self dataSetNamed:RDLStringTableDataSetName query:nil source:@"Text"];
  [strings setFieldNames:@[ RDLStringTableKeyField, RDLStringTableValueField ]];
  [report.dataSets addObject:strings];
  RDLTextbox *title = [[RDLTextbox alloc] init];
  title.name = @"Title";
  title.value = [RDLValue valueWithSource:@"=Lookup(\"Title\", Fields!Key.Value, Fields!Value.Value, \"Strings\")"];
  title.width = 3;
  title.height = 0.3;
  [report.body.items addObject:title];

  NSString * (^titleFor)(NSString *) = ^NSString *(NSString *language) {
    RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
    environment.userLanguage = language;
    environment.stringTable = [RDLStringTable stringTableNamed:@"Localizable" inDirectory:folder error:NULL];
    RDLDataEvaluation *evaluation = [[RDLDataEvaluation alloc] initWithReport:report binder:nil];
    [evaluation evaluateWithParameters:@{} environment:environment];
    for (RDLLaidOutPage *page in [RDLGenerator pagesForReport:report parameters:@{} environment:environment])
      for (RDLLaidOutItem *item in page.items)
        if ([item.name isEqualToString:@"Title"])
          return [item isKindOfClass:[RDLLaidOutTextbox class]] ? [(RDLLaidOutTextbox *)item text] : nil;
    return nil;
  };
  NSString *french = titleFor(@"fr-FR"), *english = titleFor(@"en-US");
  if (![french isEqualToString:@"Facture"] || ![english isEqualToString:@"Invoice"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the title should follow the reader: fr-FR %@, en-US %@", french, english]);
}

- (void)testADataSourceSaysWhatItReads {
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.dataProvider = @"CSV";
  source.connectString = @"data=a,b;hasheaders=false;use=embedded";
  XCTAssertEqual(source.providerKind, RDLDataProviderKindCSV);
  XCTAssertEqualObjects(source.keptData, @"a,b");
  XCTAssertNil(source.documentPath);
  XCTAssertEqual(source.documentSource, RDLDocumentSourceEmbedded);
  XCTAssertEqualObjects([source connectionOption:@"HasHeaders"], @"false");

  source.connectString = [source connectStringNamingDocument:@"live.csv" reading:RDLDocumentSourceFile];
  XCTAssertEqualObjects(source.documentPath, @"live.csv");
  XCTAssertEqualObjects(source.keptData, @"a,b");
  XCTAssertEqual(source.documentSource, RDLDocumentSourceFile);
  XCTAssertEqualObjects([source connectionOption:@"hasheaders"], @"false");

  source.connectString = [source connectStringMovedToDocument:@"moved.csv"];
  XCTAssertEqualObjects(source.documentPath, @"moved.csv");
  XCTAssertNil(source.keptData);
  XCTAssertEqualObjects([source connectionOption:@"hasheaders"], @"false");

  source.dataProvider = @"SQL";
  XCTAssertNil([source connectStringNamingDocument:@"x" reading:RDLDocumentSourceFile]);
}

@end
