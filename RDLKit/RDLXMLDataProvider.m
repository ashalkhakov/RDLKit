/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLXMLDataProvider.h"
#import "RDLCompatibility.h"
#import "RDLDataProviderInternal.h"

@implementation RDLXMLDataProvider

- (NSString *)name {
  return @"XML";
}

// A child with children of its own stays as rows, for a nested region: <Order><Lines><Line/><Line/></Lines></Order>.
static id RDLRowFromElement(NSXMLElement *el) {
  NSMutableDictionary *row = [NSMutableDictionary dictionary];
  for (NSXMLNode *attr in [el attributes]) {
    NSString *name = [attr name];
    if ([name length])
      row[name] = [attr stringValue] ?: @"";
  }
  NSMutableDictionary<NSString *, NSMutableArray *> *repeated = [NSMutableDictionary dictionary];
  for (NSXMLNode *child in [el children]) {
    if (child.kind != NSXMLElementKind)
      continue;
    NSXMLElement *ce = (NSXMLElement *)child;
    NSString *name = [ce localName] ?: [ce name];
    if ([name length] == 0)
      continue;
    BOOL isLeaf = YES;
    for (NSXMLNode *grand in [ce children])
      if (grand.kind == NSXMLElementKind)
        isLeaf = NO;
    id value = (isLeaf && [[ce attributes] count] == 0) ? (id)([ce stringValue] ?: @"")
                                                        : (id)RDLRowFromElement(ce);
    // A repeated element becomes a list, the shape a nested region wants.
    if (row[name] == nil && repeated[name] == nil) {
      row[name] = value;
    } else {
      NSMutableArray *list = repeated[name];
      if (list == nil) {
        list = [NSMutableArray arrayWithObject:row[name]];
        repeated[name] = list;
      }
      [list addObject:value];
      row[name] = list;
    }
  }
  if ([row count] == 0)
    return [el stringValue] ?: @"";
  return row;
}

static id RDLValueOfNode(NSXMLNode *node) {
  if (node.kind == NSXMLElementKind)
    return RDLRowFromElement((NSXMLElement *)node);
  return [node stringValue] ?: @"";
}

// "@No", "Customer/Name", "Line[1]/@Item". nil when not an XPath or it selects nothing, so plain child names keep working.
static id RDLXMLValueForPath(NSXMLElement *el, NSString *path) {
  if ([path length] == 0)
    return nil;
  NSError *pathError = nil;
  NSArray *nodes = [el nodesForXPath:path error:&pathError];
  if ([nodes count] == 0)
    return nil;
  if ([nodes count] == 1)
    return RDLValueOfNode(nodes[0]);
  NSMutableArray *values = [NSMutableArray array];
  for (NSXMLNode *node in nodes)
    [values addObject:RDLValueOfNode(node)];
  return values;
}

// Only columns the row lacks: reading the element already found the rest.
static void RDLAddDeclaredColumns(NSMutableDictionary *row, NSXMLElement *el, RDLDataSet *dataSet) {
  for (RDLField *field in dataSet.fields) {
    NSString *key = [field rowKey];
    if ([key length] == 0 || row[key] != nil)
      continue;
    id value = RDLXMLValueForPath(el, key);
    if (value != nil)
      row[key] = value;
  }
}

- (NSArray *)rowsFromData:(NSData *)documentData
                   query:(NSString *)query
                 dataSet:(RDLDataSet *)dataSet
              properties:(NSDictionary<NSString *, NSString *> *)properties
                   error:(NSError **)error {
  RDL_UNUSED(properties);
  if (documentData == nil) {
    if (error)
      *error = RDLDataError(27, @"there is no XML to read");
    return nil;
  }
  NSError *xmlError = nil;
  NSXMLDocument *doc = [[NSXMLDocument alloc] initWithData:documentData
                                                  options:NSXMLNodePreserveWhitespace
                                                    error:&xmlError];
  if (doc == nil) {
    if (error)
      *error = xmlError ?: RDLDataError(28, @"the document is not XML");
    return nil;
  }
  NSString *xpath = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSArray *nodes = nil;
  if ([xpath length] == 0) {
    // No XPath: the root's element children are the rows.
    NSMutableArray *children = [NSMutableArray array];
    for (NSXMLNode *child in [[doc rootElement] children])
      if (child.kind == NSXMLElementKind)
        [children addObject:child];
    nodes = children;
  } else {
    NSError *pathError = nil;
    nodes = [doc nodesForXPath:xpath error:&pathError];
    if (nodes == nil) {
      if (error)
        *error = pathError ?: RDLDataError(29, [NSString stringWithFormat:
                                                             @"'%@' is not an XPath this "
                                                             @"document understands",
                                                             xpath]);
      return nil;
    }
  }
  NSMutableArray *rows = [NSMutableArray array];
  for (NSXMLNode *node in nodes) {
    if (node.kind == NSXMLElementKind) {
      id read = RDLRowFromElement((NSXMLElement *)node);
      NSMutableDictionary *row =
          [read isKindOfClass:[NSDictionary class]]
              ? [read mutableCopy]
              : [@{([node localName] ?: @"Value") : read} mutableCopy];
      RDLAddDeclaredColumns(row, (NSXMLElement *)node, dataSet);
      [rows addObject:row];
    } else if ([[node stringValue] length]) {
      // Selected attributes or text are rows of one field named after what was selected.
      [rows addObject:@{([node name] ?: @"Value") : [node stringValue]}];
    }
  }
  return rows;
}

@end

