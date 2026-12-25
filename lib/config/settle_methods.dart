// Temporary: card, payment link and ATM are off until the owner confirms them.
// These lists gate choosing a method. They never hide money already recorded
// under a method that is off, so every method keeps its name below.
//
// Before adding one: 'pos' and 'link' can join either list. 'atm' and 'bank' must
// never go in kEnabledSplitMethods, which the door dialog also offers: the server
// refuses them there.

/// Methods the driver can choose for a hand-in.
const kEnabledSettleMethods = ['cash', 'fawran', 'bank'];

/// Methods the driver can choose as parts of a split.
const kEnabledSplitMethods = ['cash', 'fawran'];

/// Display names, including the server's 'pos' (a card leg) and 'card' (its total).
const kMethodNames = {
  'cash': 'Cash',
  'pos': 'Card / POS',
  'card': 'Card / POS',
  'fawran': 'Fawran',
  'link': 'Payment link',
  'bank': 'Bank transfer',
  'atm': 'ATM deposit',
};
