#import "ApolloHiddenSaved.h"
#import "ApolloAccountCredentials.h"
#import "ApolloToast.h"

// Editing also lists saved titles for posts Reddit can no longer return.
// Removing a row changes only the account's local Hidden Saved file.
@implementation ApolloHiddenSavedEditor {
    NSArray<NSDictionary *> *_rows;
    UIBarButtonItem *_removeButton;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Edit Hidden Saved";
    _rows = ApolloHiddenSavedRead(self.account);
    self.tableView.allowsMultipleSelectionDuringEditing = YES;
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"bookmark"];
    [self setEditing:YES animated:NO];
    _removeButton = [[UIBarButtonItem alloc] initWithTitle:@"Remove" style:UIBarButtonItemStylePlain
                                                    target:self action:@selector(removeSelected)];
    _removeButton.enabled = NO;
    self.navigationItem.rightBarButtonItem = _removeButton;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"bookmark" forIndexPath:path];
    cell.textLabel.text = _rows[path.row][@"title"] ?: @"Saved post";
    cell.textLabel.numberOfLines = 0;
    return cell;
}

- (void)updateSelection {
    NSUInteger count = self.tableView.indexPathsForSelectedRows.count;
    _removeButton.enabled = count > 0;
    _removeButton.title = count ? [NSString stringWithFormat:@"Remove (%lu)", (unsigned long)count] : @"Remove";
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [self updateSelection];
}
- (void)tableView:(UITableView *)tableView didDeselectRowAtIndexPath:(NSIndexPath *)path {
    [self updateSelection];
}

- (void)removeSelected {
    if (![self.account isEqualToString:ApolloActiveAccountUsername().lowercaseString]) return;
    NSMutableSet *ids = [NSMutableSet set];
    for (NSIndexPath *path in self.tableView.indexPathsForSelectedRows) [ids addObject:_rows[path.row][@"id"]];
    if (!ids.count) return;
    NSMutableArray *remaining = [NSMutableArray array];
    for (NSDictionary *row in ApolloHiddenSavedRead(self.account)) {
        if (![ids containsObject:row[@"id"]]) [remaining addObject:row];
    }
    if (ApolloHiddenSavedWrite(remaining, self.account)) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        ApolloShowToastWithStyle(@"Couldn’t remove posts", @"Your hidden saves are intact.", ApolloToastStyleError, nil);
    }
}
@end
