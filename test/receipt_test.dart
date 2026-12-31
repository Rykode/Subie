import 'package:flutter_test/flutter_test.dart';
import 'package:subie/data/receipt.dart';
import 'package:subie/data/subscription.dart';

/// A two-column receipt, its label and value read as separate lines. A row
/// written "label|value" is split; a height above 1 is larger print.
List<Seen> picture(List<(String, double)> rows) {
  var y = 0.0;
  final out = <Seen>[];
  for (final (text, size) in rows) {
    final height = 24 * size;
    final parts = text.split('|');
    for (final (i, part) in parts.indexed) {
      out.add((text: part, left: i * 400, top: y + i, right: i * 400 + 200, bottom: y + height + i));
    }
    y += height + 30;
  }
  return out.reversed.toList();
}

final today = DateTime(2027, 1, 7);

void main() {
  tearDown(() => home = 'PKR');

  test('a card receipt with its rate and charges', () {
    final got = readReceipt(picture([
      ('CLOUDFLARE +15550100000 US', 1.3),
      ('Online Transaction', 1),
      ('Rs. 3,078.00', 3),
      ('31 Dec 2026, 05:51 PM', 1),
      ('Transaction Amount|USD 10.00', 1),
      ('Visa Interbank Rate (USD)|Rs. 276.00', 1),
      ('Transaction Amount (PKR)|Rs. 2,760.00', 1),
      ('Fees and Government Taxes|Rs. 318.00', 1),
      ('Int. Transaction Fees|Rs. 132.00', 1),
      ('SST on Int. Transaction Fees|Rs. 20.00', 1),
      ('FX Settlement Costs|Rs. 166.00', 1),
      ('Total Amount|Rs. 3,078.00', 1),
      ('Transaction ID|123456', 1),
      ('Card|Visa ●●●●1111', 1),
      ('Merchant Category|Computer Software Stores', 1),
      ('Merchant Details|CLOUDFLARE', 1),
      ('+15550100000 US', 1),
    ]), rates: const {}, today: today)!;
    expect((got.name, got.amount, got.currency), ('Cloudflare', 10.0, 'USD'));
    expect(got.date, DateTime(2026, 12, 31));
    expect((got.tax, got.estimated, got.card), (11.52, false, 'Visa ••1111'));
  });

  test('only a total beside the foreign price: the charges are estimated', () {
    final got = readReceipt(picture([
      ('PAYPAL *STEAM', 1.3),
      ('Rs 3,000', 3),
      ('Jan 5, 2027', 1),
      ('Original amount|10.00 USD', 1),
    ]), rates: const {'USD': 280}, today: today)!;
    expect((got.name, got.amount, got.currency, got.tax, got.estimated), ('Steam', 10.0, 'USD', 7.14, true));
    expect(got.date, DateTime(2027, 1, 5));
  });

  test('a payment at home, and a picture with no price', () {
    final got = readReceipt(picture([('Jazz Internet', 1.3), ('PKR 1,500', 3), ('05/01/2027', 1), ('Available balance|Rs. 9,000', 1)]), rates: const {}, today: today)!;
    expect((got.name, got.amount, got.currency, got.tax), ('Jazz Internet', 1500.0, 'PKR', null));
    expect(got.date, DateTime(2027, 1, 5));
    expect(readReceipt(picture([('Holiday photo', 1), ('2027', 2)]), rates: const {}, today: today), isNull);
    expect(readReceipt(const [], rates: const {}, today: today), isNull);
  });

  Receipt? read(List<(String, double)> rows, {Rates rates = const {}}) => readReceipt(picture(rows), rates: rates, today: today);
  (double, String)? price(List<(String, double)> rows) {
    final got = read(rows);
    return got == null ? null : (got.amount, got.currency);
  }

  test('other figures are never taken for the price', () {
    expect(price([('Your card 1234 PKR 1,500.00 was used at NETFLIX.COM', 1)]), (1500.0, 'PKR'));
    expect(price([('Card ending 4821 USD 10.00 at OPENAI', 1)]), (10.0, 'USD'));
    expect(price([('Txn on 31/12/2026 PKR 1,500.00 at NETFLIX', 1)]), (1500.0, 'PKR'));
    for (final big in ['RS 1,500', 'Rs, 1,500', 'Rs.|1,500']) {
      expect(price([(big, 3), ('Available balance|Rs. 45,000', 1), ('Fee|Rs. 15.00', 1)]), (1500.0, 'PKR'), reason: big);
    }
    expect(price([('1,500.00', 3), ('Remaining limit|PKR 98,500', 1), ('Fee|Rs. 15', 1)]), isNull);
    expect(price([('Rs 1,500', 3), ('Total balance', 1), ('Rs 45,000', 1)]), (1500.0, 'PKR'));
    expect(price([(r'Total|$15.49', 1), (r'Total savings|$5.00', 1)]), (15.49, 'USD'));
    expect(price([('Rs. 6,000.00', 3), ('Exchange rate', 1), ('1 USD = PKR 280.00', 1), ('Original amount', 1), ('USD 20.00', 1)]), (20.0, 'USD'));
    expect(price([('USD 20.00', 3), ('Charged|PKR 6,000.00', 1)]), (20.0, 'USD'));
  });

  test('figures are read whole, and a code settles which dollar', () {
    for (final (written, means) in [
      ('IDR 1.250.000', 1250000.0), ('₫ 1.250.000', 1250000.0), ('Rs. 3, 078.00', 3078.0),
      ('SEK 1 299,00', 1299.0), ('Rs. 3,078,00', 3078.0), ('TRY 1.234,56', 1234.56), ('₩17,000', 17000.0), ('13,99 €', 13.99),
    ]) {
      expect(price([(written, 2)])?.$1, means, reason: written);
    }
    expect(price([(r'$13.99 CAD', 2)]), (13.99, 'CAD'));
    home = 'CAD';
    expect(price([(r'$10.00 USD', 2)]), (10.0, 'USD'));
  });

  test('names and dates come from the payment itself', () {
    expect(read([('9:41 Jazz LTE 87%', 1.4), ('Rs 500', 3), ('Merchant', 1), ('Apple TV', 1)])!.name, 'Apple TV');
    final got = read([('Apple', 1.3), ('Invoice date 5 Jan 2027', 1.4), (r'$9.99', 3), ('Next billing date Feb 5, 2027', 1), ('Paid on Jan 5, 2027', 1)])!;
    expect((got.name, got.date), ('Apple', DateTime(2027, 1, 5)));
    expect(read([(r'$9.99', 3), ('01/05/2027', 1)])!.date, DateTime(2027, 1, 5));
    expect(() => read([('Transaction declined', 1), ('Rs 500', 3)]), throwsFormatException);
    expect(() => read([('Refund', 1), ('Rs 500', 3)]), throwsFormatException);
  });

  test('fees, taxes and other totals are not the price', () {
    expect(price([('Total amount|Rs. 1,520', 1), ('Total fees|Rs. 20', 1)]), (1520.0, 'PKR'));
    expect(price([(r'$10.79', 3), (r'Total tax|$0.80', 1)]), (10.79, 'USD'));
    expect(price([('Debited from your savings account PKR 1,500.00 at NETFLIX. Fee PKR 15.00', 1)]), (1500.0, 'PKR'));
    expect(price([(r'Kindle Unlimited $11.99', 1), (r'Tax $0.96', 1)]), (11.99, 'USD'));
    expect(price([('Amount 1,500.00', 1), ('Fee Rs. 15.00', 1)]), isNull);
    expect(price([('Rs 1,500', 3), ('Total spent this month|Rs 23,000', 1)]), (1500.0, 'PKR'));
  });

  test('a price stops where it ends', () {
    for (final (written, means) in [
      ('NETFLIX debited Rs. 1,500. 05 Jan 2027', 1500.0), ('Paid Rs.649, 05-01-2027 at NETFLIX', 649.0),
      ('You spent PKR 1,500, 31 Dec 2026', 1500.0), ('paid Rs 500 111 for help', 500.0),
      ('KWD 4.500', 4.5), ('KWD 12.750', 12.75),
    ]) {
      expect(price([(written, 2)])?.$1, means, reason: written);
    }
    expect(price([(r'OPENAI $20.00 PKR 5,600.00 charged', 1)]), (20.0, 'USD'));
    expect(price([('Rs. 1,5OO', 2)]), isNull);
    expect(price([("CHF 1'234.50", 2)]), isNull);
    expect(price([('TRY 30 days free', 2), (r'then $9.99/month', 1)]), (9.99, 'USD'));
  });

  test('money coming in, the other way of writing a rate, and dates', () {
    for (final said in ['Your refund Rs. 1,500 from NETFLIX has been credited', 'Rs. 50,000 credited to your account from ACME', 'Failed']) {
      expect(() => read([(said, 1), ('Rs. 1,500', 3)]), throwsFormatException, reason: said);
    }
    expect(read([('USD 20.00', 3), ('Date 05/01/2027', 1)])!.date, DateTime(2027, 1, 5));
    home = 'EUR';
    expect(price([('€19.40', 3), ('Original amount|20.00 USD', 1), ('Exchange rate|1 EUR = 1.0627 USD', 1)]), (20.0, 'USD'));
  });

  test('a rate that makes no sense adds no charges', () {
    final got = readReceipt(picture([('Netflix.com', 1.3), ('Rs. 9,000', 3), ('Amount|USD 10.00', 1), ('Rate|Rs. 280.00', 1)]), rates: const {}, today: today)!;
    expect((got.name, got.tax), ('Netflix', null));
  });
}
