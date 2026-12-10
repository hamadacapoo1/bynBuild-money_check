import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MoneyApp());

const denoms = <double>[200, 100, 50, 20, 10, 5, 1, 0.5, 0.25];

String fmt(double v) {
  v = (v * 100).round() / 100;
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  var s = v.toStringAsFixed(2);
  if (s.endsWith('0')) s = s.substring(0, s.length - 1);
  return s;
}

double? parseNum(String t) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var s = t.trim().replaceAll('٫', '.').replaceAll(',', '.').replaceAll('،', '.');
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(ar[i], '$i');
  }
  return double.tryParse(s);
}

String denomLabel(double d) {
  if (d == 0.5) return 'نص جنيه';
  if (d == 0.25) return 'ربع جنيه';
  return '${fmt(d)} جنيه';
}

class Product {
  String name;
  double price;
  int qty;
  bool buy;
  Product(this.name, this.price, this.qty, this.buy);
  double get total => price * qty;
  Map<String, dynamic> toJson() =>
      {'name': name, 'price': price, 'qty': qty, 'buy': buy};
  factory Product.fromJson(Map<String, dynamic> j) => Product(
        (j['name'] ?? 'منتج').toString(),
        (j['price'] as num).toDouble(),
        (j['qty'] as num).toInt(),
        j['buy'] == true,
      );
}

class Item {
  String name;
  double price;
  Item(this.name, this.price);
  Map<String, dynamic> toJson() => {'name': name, 'price': price};
  factory Item.fromJson(Map<String, dynamic> j) => Item(
        (j['name'] ?? 'منتج').toString(),
        (j['price'] as num).toDouble(),
      );
}

String norm(String s) => s.trim().toLowerCase();

class MoneyApp extends StatelessWidget {
  const MoneyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'حاسبة الفلوس',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Home(),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Map<String, int> counts = {};
  List<Product> products = [];
  List<Item> catalog = [];
  String search = '';
  int tab = 0;
  bool loaded = false;
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      final c = prefs!.getString('counts');
      final p = prefs!.getString('products');
      if (c != null) {
        counts = (jsonDecode(c) as Map)
            .map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
      }
      if (p != null) {
        products = (jsonDecode(p) as List)
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      final cat = prefs!.getString('catalog');
      if (cat != null) {
        catalog = (jsonDecode(cat) as List)
            .map((e) => Item.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } else {
        // أول مرة: المنتجات القديمة تتحفظ تلقائي
        for (final x in products) {
          if (_findItem(x.name) == null) catalog.add(Item(x.name, x.price));
        }
      }
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  void _save() {
    try {
      prefs?.setString('counts', jsonEncode(counts));
      prefs?.setString(
          'products', jsonEncode(products.map((e) => e.toJson()).toList()));
      prefs?.setString(
          'catalog', jsonEncode(catalog.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  void update(VoidCallback fn) {
    setState(fn);
    _save();
  }

  int count(double d) => counts[fmt(d)] ?? 0;

  double get money {
    double s = 0;
    for (final d in denoms) {
      s += d * count(d);
    }
    return s;
  }

  double get need {
    double s = 0;
    for (final p in products) {
      if (p.buy) s += p.total;
    }
    return s;
  }

  Future<bool> _confirm(String msg) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(msg),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('لا')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('أيوه')),
        ],
      ),
    );
    return r == true;
  }

  Future<int?> _askCount(String title, int cur) async {
    final c = TextEditingController(text: cur == 0 ? '' : '$cur');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'العدد'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                final v = parseNum(c.text)?.toInt() ?? 0;
                Navigator.pop(ctx, v < 0 ? 0 : v);
              },
              child: const Text('تم')),
        ],
      ),
    );
  }

  Future<void> _productDialog([int? index]) async {
    final p = index == null ? null : products[index];
    final n = TextEditingController(text: p?.name ?? '');
    final pr = TextEditingController(text: p == null ? '' : fmt(p.price));
    final q = TextEditingController(text: p == null ? '1' : '${p.qty}');
    String? err;
    bool saveIt = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(p == null ? 'منتج جديد' : 'تعديل المنتج'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: n,
                autofocus: p == null,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'اسم المنتج'),
              ),
              TextField(
                controller: pr,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'السعر'),
              ),
              TextField(
                controller: q,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الكمية'),
              ),
              if (p == null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: saveIt,
                  onChanged: (v) => setD(() => saveIt = v ?? false),
                  title: const Text('احفظه في المنتجات المحفوظة'),
                ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final price = parseNum(pr.text);
                final qty = parseNum(q.text)?.toInt();
                if (price == null || price < 0) {
                  setD(() => err = 'اكتب السعر صح');
                } else if (qty == null || qty < 1) {
                  setD(() => err = 'الكمية لازم 1 أو أكتر');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final price = parseNum(pr.text)!;
    final qty = parseNum(q.text)!.toInt();
    final name = n.text.trim().isEmpty ? 'منتج' : n.text.trim();
    update(() {
      if (p == null) {
        products.add(Product(name, price, qty, true));
        if (saveIt && _findItem(name) == null) {
          catalog.add(Item(name, price));
        }
      } else {
        p.name = name;
        p.price = price;
        p.qty = qty;
      }
    });
  }

  Item? _findItem(String name) {
    for (final i in catalog) {
      if (norm(i.name) == norm(name)) return i;
    }
    return null;
  }

  Product? _findProduct(String name) {
    for (final p in products) {
      if (norm(p.name) == norm(name)) return p;
    }
    return null;
  }

  int _qtyInList(Item it) => _findProduct(it.name)?.qty ?? 0;

  void _addToList(Item it) {
    update(() {
      final p = _findProduct(it.name);
      if (p == null) {
        products.add(Product(it.name, it.price, 1, true));
      } else {
        p.qty++;
        p.buy = true;
      }
    });
  }

  List<Item> _filtered(String q) {
    final list = q.trim().isEmpty
        ? List<Item>.from(catalog)
        : catalog.where((i) => norm(i.name).contains(norm(q))).toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  // إضافة / تعديل منتج محفوظ
  Future<void> _itemDialog([Item? it]) async {
    final n = TextEditingController(text: it?.name ?? '');
    final pr = TextEditingController(text: it == null ? '' : fmt(it.price));
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(it == null ? 'حفظ منتج جديد' : 'تعديل منتج محفوظ'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: n,
                autofocus: it == null,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'اسم المنتج'),
              ),
              TextField(
                controller: pr,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'السعر'),
              ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final name = n.text.trim();
                final price = parseNum(pr.text);
                final same = _findItem(name);
                if (name.isEmpty) {
                  setD(() => err = 'اكتب اسم المنتج');
                } else if (price == null || price < 0) {
                  setD(() => err = 'اكتب السعر صح');
                } else if (same != null && same != it) {
                  setD(() => err = 'المنتج ده محفوظ قبل كده');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final name = n.text.trim();
    final price = parseNum(pr.text)!;
    update(() {
      if (it == null) {
        catalog.add(Item(name, price));
      } else {
        // تحديث السعر والاسم في قائمة المشتريات كمان
        final p = _findProduct(it.name);
        if (p != null) {
          p.name = name;
          p.price = price;
        }
        it.name = name;
        it.price = price;
      }
    });
  }

  // نافذة الاختيار من المنتجات المحفوظة
  Future<void> _pickSheet() async {
    String q = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final list = _filtered(q);
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.8,
            child: Padding(
              padding: EdgeInsets.only(
                  left: 12,
                  right: 12,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Column(children: [
                const Text('اختار من المنتجات المحفوظة',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'ابحث عن منتج',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setS(() => q = v),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: list.isEmpty
                      ? Center(
                          child: Text(
                            catalog.isEmpty
                                ? 'مفيش منتجات محفوظة لسه\nروح لصفحة "المحفوظة" وضيف منتجاتك'
                                : 'مفيش منتج بالاسم ده',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 16),
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (c, i) {
                            final it = list[i];
                            final inList = _qtyInList(it);
                            return Card(
                              child: ListTile(
                                onTap: () {
                                  _addToList(it);
                                  setS(() {});
                                },
                                title: Text(it.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                subtitle: Text('${fmt(it.price)} جنيه'),
                                trailing: inList > 0
                                    ? CircleAvatar(
                                        radius: 16,
                                        child: Text('$inList'))
                                    : const Icon(Icons.add_shopping_cart),
                              ),
                            );
                          },
                        ),
                ),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _productDialog();
                      },
                      icon: const Icon(Icons.edit),
                      label: const Text('منتج مش محفوظ'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('تم'),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
              ]),
            ),
          );
        },
      ),
    );
  }

  // ---------- المنتجات المحفوظة ----------
  Widget _catalogTab() {
    final list = _filtered(search);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'ابحث في المنتجات المحفوظة',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => search = v),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    catalog.isEmpty
                        ? 'مفيش منتجات محفوظة\nاضغط + واحفظ منتجاتك وأسعارها مرة واحدة'
                        : 'مفيش منتج بالاسم ده',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                itemCount: list.length,
                itemBuilder: (ctx, i) {
                  final it = list[i];
                  final inList = _qtyInList(it);
                  return Dismissible(
                    key: ObjectKey(it),
                    background: Container(
                      color: Colors.red,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    secondaryBackground: Container(
                      color: Colors.red,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    confirmDismiss: (_) =>
                        _confirm('تمسح "${it.name}" من المنتجات المحفوظة؟'),
                    onDismissed: (_) => update(() => catalog.remove(it)),
                    child: Card(
                      child: ListTile(
                        onTap: () => _itemDialog(it),
                        title: Text(it.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${fmt(it.price)} جنيه'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (inList > 0)
                            Text('في القائمة: $inList  ',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary)),
                          IconButton.filledTonal(
                            tooltip: 'أضف للمشتريات',
                            onPressed: () => _addToList(it),
                            icon: const Icon(Icons.add_shopping_cart),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);
  }

  // ---------- الفلوس ----------
  Widget _moneyTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(children: [
              const Text('إجمالي الفلوس اللي معاك',
                  style: TextStyle(fontSize: 16)),
              const SizedBox(height: 6),
              Text('${fmt(money)} جنيه',
                  style: const TextStyle(
                      fontSize: 34, fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        for (final d in denoms)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                SizedBox(
                  width: 82,
                  child: Text(denomLabel(d),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                IconButton.filledTonal(
                  onPressed: count(d) > 0
                      ? () => update(() => counts[fmt(d)] = count(d) - 1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                InkWell(
                  onTap: () async {
                    final v = await _askCount(denomLabel(d), count(d));
                    if (v != null) update(() => counts[fmt(d)] = v);
                  },
                  child: Container(
                    width: 52,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('${count(d)}',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                ),
                IconButton.filled(
                  onPressed: () => update(() => counts[fmt(d)] = count(d) + 1),
                  icon: const Icon(Icons.add),
                ),
                Expanded(
                  child: Text(
                    '${fmt(d * count(d))}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ---------- المنتجات ----------
  Widget _productsTab() {
    if (products.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('قائمة المشتريات فاضية\nاضغط \"أضف\" واختار من منتجاتك المحفوظة',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      itemCount: products.length,
      itemBuilder: (ctx, i) {
        final p = products[i];
        return Dismissible(
          key: ObjectKey(p),
          direction: DismissDirection.horizontal,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          secondaryBackground: Container(
            color: Colors.red,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) => update(() => products.remove(p)),
          child: Card(
            child: ListTile(
              onTap: () => _productDialog(i),
              leading: Checkbox(
                value: p.buy,
                onChanged: (v) => update(() => p.buy = v ?? false),
              ),
              title: Text(p.name,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: p.buy ? null : TextDecoration.lineThrough)),
              subtitle: Text(
                  '${fmt(p.price)} × ${p.qty} = ${fmt(p.total)} جنيه'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  onPressed: p.qty > 1 ? () => update(() => p.qty--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('${p.qty}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: () => update(() => p.qty++),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }

  // ---------- النتيجة ----------
  Widget _resultTab() {
    final m = money;
    final n = need;
    final diff = m - n;
    final enough = diff >= 0;
    final color = enough ? Colors.green.shade700 : Colors.red.shade700;
    final hasItems = products.any((p) => p.buy);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: color,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(children: [
              Icon(enough ? Icons.check_circle : Icons.cancel,
                  color: Colors.white, size: 64),
              const SizedBox(height: 10),
              Text(
                !hasItems
                    ? 'اختار منتجات الأول'
                    : enough
                        ? 'الفلوس تكفي، تقدر تجيبها ✅'
                        : 'الفلوس مش هتكفي ❌',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold),
              ),
              if (hasItems) ...[
                const SizedBox(height: 10),
                Text(
                  enough
                      ? 'هيفضل معاك ${fmt(diff)} جنيه'
                      : 'ناقصك ${fmt(-diff)} جنيه عشان تجيبها',
                  style: const TextStyle(color: Colors.white, fontSize: 20),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _line('الفلوس اللي معاك', '${fmt(m)} جنيه'),
        _line('إجمالي المنتجات المختارة', '${fmt(n)} جنيه'),
        _line(enough ? 'المتبقي' : 'الناقص', '${fmt(diff.abs())} جنيه'),
      ],
    );
  }

  Widget _line(String a, String b) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(a, style: const TextStyle(fontSize: 16)),
              Text(b,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );

  Widget _summaryBar() {
    final diff = money - need;
    final enough = diff >= 0;
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('معاك: ${fmt(money)}'),
          Text('المطلوب: ${fmt(need)}'),
          Text(
            enough ? 'فاضل: ${fmt(diff)}' : 'ناقص: ${fmt(-diff)}',
            style: TextStyle(
                color: enough ? Colors.green.shade800 : Colors.red.shade800,
                fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = [_moneyTab(), _catalogTab(), _productsTab(), _resultTab()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة الفلوس'),
        actions: [
          PopupMenuButton<int>(
            onSelected: (v) async {
              if (v == 0 && await _confirm('تصفّر كل الفئات؟')) {
                update(() => counts.clear());
              } else if (v == 1 &&
                  await _confirm('تفضّي قائمة المشتريات؟\n(المنتجات المحفوظة مش هتتمسح)')) {
                update(() => products.clear());
              } else if (v == 2 &&
                  await _confirm('تمسح كل المنتجات المحفوظة؟')) {
                update(() => catalog.clear());
              }
            },
            itemBuilder: (c) => const [
              PopupMenuItem(value: 0, child: Text('تصفير الفلوس')),
              PopupMenuItem(value: 1, child: Text('تفضية قائمة المشتريات')),
              PopupMenuItem(value: 2, child: Text('مسح المنتجات المحفوظة')),
            ],
          ),
        ],
      ),
      body: pages[tab],
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => _itemDialog(),
              icon: const Icon(Icons.add),
              label: const Text('منتج جديد'),
            )
          : tab == 2
              ? FloatingActionButton.extended(
                  onPressed: _pickSheet,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('أضف'),
                )
              : null,
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        _summaryBar(),
        NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: 'الفلوس'),
            NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: 'المحفوظة'),
            NavigationDestination(
                icon: Icon(Icons.shopping_cart_outlined),
                selectedIcon: Icon(Icons.shopping_cart),
                label: 'المشتريات'),
            NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon: Icon(Icons.fact_check),
                label: 'النتيجة'),
          ],
        ),
      ]),
    );
  }
}
