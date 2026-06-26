import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'database_service.dart';

// --- INITIALIZATION ---
const String supabaseUrl = 'https://aoxwxlmxdlzdvzgfkbyf.supabase.co';
const String supabaseAnonKey = 'sb_publishable_ce396kR63GQhtl2pA4jEkA_fHRQmJJu';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi database hanya untuk Windows/Linux (bukan Web)
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );

  // Muat preferensi tema sebelum aplikasi dijalankan
  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('isDark') ?? false;

  runApp(CaloTrackPremiumApp(initialIsDark: isDark));
}

class CaloTrackPremiumApp extends StatefulWidget {
  final bool initialIsDark;
  const CaloTrackPremiumApp({super.key, required this.initialIsDark});

  static _CaloTrackPremiumAppState of(BuildContext context) =>
      context.findAncestorStateOfType<_CaloTrackPremiumAppState>()!;

  @override
  State<CaloTrackPremiumApp> createState() => _CaloTrackPremiumAppState();
}

class _CaloTrackPremiumAppState extends State<CaloTrackPremiumApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    // Gunakan nilai awal yang dikirim dari fungsi main()
    _themeMode = widget.initialIsDark ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> toggleTheme(bool isDark) async {
    setState(() {
      _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDark', isDark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CaloTrack Premium',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData.from(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4CAF50),
          brightness: Brightness.light,
          primary: const Color(0xFF4CAF50),
          secondary: const Color(0xFF8BC34A),
          surface: const Color(0xFFF0F4F0),
        ),
        useMaterial3: true,
      ).copyWith(
        textTheme: GoogleFonts.outfitTextTheme(),
      ),
      darkTheme: ThemeData.from(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4CAF50),
          brightness: Brightness.dark,
          primary: const Color(0xFF81C784),
          secondary: const Color(0xFF66BB6A),
          surface: const Color(0xFF121212),
        ),
        useMaterial3: true,
      ).copyWith(
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
      ),
      home: const MainScreen(),
    );
  }
}

// Data class for Food Items
class FoodLogItem {
  final String id;
  final String name;
  final int calories;
  final String category;
  final int protein;
  final int carbs;
  final int fats;

  FoodLogItem({
    required this.id,
    required this.name,
    required this.calories,
    required this.category,
    required this.protein,
    required this.carbs,
    required this.fats,
  });

  factory FoodLogItem.fromMap(Map<String, dynamic> map) {
    return FoodLogItem(
      id: map['id'].toString(),
      name: map['name'] ?? 'Unknown',
      calories: map['calories'] ?? 0,
      category: map['category'] ?? 'Snacks',
      protein: map['protein'] ?? 0,
      carbs: map['carbs'] ?? 0,
      fats: map['fats'] ?? 0,
    );
  }
}

class Recipe {
  final String title;
  final String kcal;
  final String image;
  final String description;
  final List<String> ingredients;

  Recipe({required this.title, required this.kcal, required this.image, required this.description, required this.ingredients});
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  final _supabase = Supabase.instance.client;
  late SharedPreferences _prefs;

  // App State
  String _userName = 'Pengguna';
  int _dailyGoal = 2500;
  int _waterGlasses = 0;
  List<FoodLogItem> _foodLogs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchInitialData();
  }

  Future<void> _fetchInitialData() async {
    try {
      // 1. Muat dari SharedPreferences (Memori HP - Instan)
      _prefs = await SharedPreferences.getInstance();
      final cachedGoal = _prefs.getInt('daily_goal');
      final cachedName = _prefs.getString('user_name');
      final cachedWater = _prefs.getInt('water_glasses');
      
      setState(() {
        if (cachedGoal != null) _dailyGoal = cachedGoal;
        if (cachedName != null) _userName = cachedName;
        if (cachedWater != null) _waterGlasses = cachedWater;
      });

      // 2. Muat dari SQLite (Database HP - Instan)
      final localLogs = await DatabaseService.instance.fetchFoodLogs();
      setState(() {
        _foodLogs = localLogs;
        _isLoading = false; // LANGSUNG TAMPILKAN DATA LOKAL
      });

      // 3. Sinkronisasi dari Cloud (Latar Belakang - Hanya jika ada internet)
      _syncFromCloud();
    } catch (e) {
      debugPrint('Error fetching local data: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _syncFromCloud() async {
    try {
      // Sync Profil (Nama & Goal)
      final profileResponse = await _supabase
          .from('user_profiles')
          .select()
          .maybeSingle()
          .timeout(const Duration(seconds: 3));
      
      if (profileResponse != null) {
        final serverGoal = profileResponse['daily_goal'] ?? 2500;
        final serverName = profileResponse['user_name'] ?? _userName;
        
        setState(() {
          _dailyGoal = serverGoal;
          _userName = serverName;
        });
        
        await _prefs.setInt('daily_goal', serverGoal);
        await _prefs.setString('user_name', serverName);
      }

      // Sync Catatan Makanan
      final List<dynamic> logsResponse = await _supabase
          .from('food_logs')
          .select()
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 3));
      
      if (logsResponse.isNotEmpty) {
        final serverLogs = logsResponse.map((e) => FoodLogItem.fromMap(e)).toList();
        
        // Update database lokal dengan data terbaru dari server
        await DatabaseService.instance.clearFoodLogs();
        for (var log in serverLogs) {
          await DatabaseService.instance.insertFood(log);
        }

        setState(() {
          _foodLogs = serverLogs;
        });
      }
    } catch (e) {
      debugPrint('Sinkronisasi latar belakang dilewati: $e');
    }
  }

  int get _caloriesConsumed => _foodLogs.fold(0, (sum, item) => sum + item.calories);
  int get _caloriesRemaining => _dailyGoal - _caloriesConsumed;
  int get _totalProtein => _foodLogs.fold(0, (sum, item) => sum + item.protein);
  int get _totalCarbs => _foodLogs.fold(0, (sum, item) => sum + item.carbs);
  int get _totalFats => _foodLogs.fold(0, (sum, item) => sum + item.fats);

  Future<void> _addFood(String name, int calories, String category, int p, int c, int f) async {
    // 1. Buat ID lokal sementara
    final tempId = DateTime.now().millisecondsSinceEpoch.toString();
    final foodItem = FoodLogItem(
      id: tempId,
      name: name,
      calories: calories,
      category: category,
      protein: p,
      carbs: c,
      fats: f,
    );

    // 2. Simpan ke Lokal & Update UI terlebih dahulu (Instan)
    setState(() {
      _foodLogs.insert(0, foodItem);
    });
    await DatabaseService.instance.insertFood(foodItem);

    // 3. Coba Sinkronisasi ke Supabase di latar belakang
    try {
      await _supabase.from('food_logs').insert({
        'name': name,
        'calories': calories,
        'category': category,
        'protein': p,
        'carbs': c,
        'fats': f,
        'user_id': _supabase.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000',
      });
      debugPrint('Berhasil sinkron ke Cloud');
    } catch (e) {
      debugPrint('Gagal sinkron ke Cloud: $e');
    }
  }

  Future<void> _deleteFood(String id) async {
    // 1. Hapus dari UI secara instan
    setState(() {
      _foodLogs.removeWhere((item) => item.id == id);
    });

    // 2. Hapus dari Database Lokal
    await DatabaseService.instance.deleteFood(id);

    // 3. Coba hapus dari Cloud (Supabase)
    try {
      await _supabase.from('food_logs').delete().eq('id', id);
    } catch (e) {
      debugPrint('Gagal hapus dari Cloud: $e');
      // Tidak perlu snackbar error agar user tidak terganggu
    }
  }

  Future<void> _updateGoal(int newGoal) async {
    setState(() => _dailyGoal = newGoal);
    
    // Save to Local Cache (Instant)
    await _prefs.setInt('daily_goal', newGoal);
    
    // Save to Server (Background)
    try {
      await _supabase.from('user_profiles').upsert({
        'id': _supabase.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000',
        'daily_goal': newGoal,
        'user_name': _userName,
      });
    } catch (e) {
      debugPrint('Sync goal to Cloud failed: $e');
    }
  }

  Future<void> _updateName(String newName) async {
    setState(() => _userName = newName);
    await _prefs.setString('user_name', newName);
    try {
      await _supabase.from('user_profiles').upsert({
        'id': _supabase.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000',
        'user_name': newName,
        'daily_goal': _dailyGoal,
      });
    } catch (e) {
      debugPrint('Sync name to Cloud failed: $e');
    }
  }

  Future<void> _editFood(FoodLogItem updatedItem) async {
    // 1. Update UI
    setState(() {
      final index = _foodLogs.indexWhere((it) => it.id == updatedItem.id);
      if (index != -1) _foodLogs[index] = updatedItem;
    });

    // 2. Update Lokal
    await DatabaseService.instance.updateFood(updatedItem);

    // 3. Update Cloud
    try {
      await _supabase.from('food_logs').update({
        'name': updatedItem.name,
        'calories': updatedItem.calories,
        'category': updatedItem.category,
        'protein': updatedItem.protein,
        'carbs': updatedItem.carbs,
        'fats': updatedItem.fats,
      }).eq('id', updatedItem.id);
    } catch (e) {
      debugPrint('Sync edit to Cloud failed: $e');
    }
  }

  void _addWater() {
    setState(() {
      if (_waterGlasses < 12) _waterGlasses++;
    });
    _prefs.setInt('water_glasses', _waterGlasses);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final List<Widget> pages = [
      DashboardScreen(
        remaining: _caloriesRemaining,
        consumed: _caloriesConsumed,
        total: _dailyGoal,
        water: _waterGlasses,
        p: _totalProtein,
        c: _totalCarbs,
        f: _totalFats,
        onAddWater: _addWater,
      ),
      DiaryScreen(foodLogs: _foodLogs, onAddFood: _showAddFoodDialog, onDeleteFood: _deleteFood, onEditFood: _showEditFoodDialog),
      ProfileScreen(
        userName: _userName, 
        currentGoal: _dailyGoal, 
        onGoalUpdate: _updateGoal,
        onNameUpdate: _updateName,
      ),
    ];

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBody: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark 
              ? [const Color(0xFF1B5E20), const Color(0xFF121212)]
              : [const Color(0xFFF7FFF7), const Color(0xFFE8F5E9)],
          ),
        ),
        child: pages[_selectedIndex],
      ),
      bottomNavigationBar: CustomBottomNavBar(
        selectedIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }

  void _showAddFoodDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddFoodSheet(onAdd: _addFood),
    );
  }

  void _showEditFoodDialog(FoodLogItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddFoodSheet(onAdd: (_, __, ___, ____, _____, ______) {}, onEdit: _editFood, existingItem: item),
    );
  }
}

// --- Dashboard Screen ---
class DashboardScreen extends StatelessWidget {
  final int remaining, consumed, total, water;
  final int p, c, f;
  final VoidCallback onAddWater;

  const DashboardScreen({
    super.key,
    required this.remaining,
    required this.consumed,
    required this.total,
    required this.water,
    required this.p,
    required this.c,
    required this.f,
    required this.onAddWater,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kalori Harian', style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
                    Text('Pantau asupan nutrisi harian Anda', style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 13)),
                  ],
                ),
                const GlassIcon(icon: Icons.offline_bolt_rounded),
              ],
            ),
            const SizedBox(height: 32),
            Center(child: PremiumCalorieGauge(remaining: remaining, consumed: consumed, total: total)),
            const SizedBox(height: 44),
            const GlassSectionTitle(title: 'Rincian Makro'),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                MacroPieTile(label: 'Protein', current: p, target: 150, color: Colors.orangeAccent),
                MacroPieTile(label: 'Carbs', current: c, target: 300, color: Colors.blueAccent),
                MacroPieTile(label: 'Fats', current: f, target: 80, color: Colors.redAccent),
              ],
            ),
            const SizedBox(height: 32),
            const GlassSectionTitle(title: 'Pelacakan Air'),
            const SizedBox(height: 16),
            WaterGlassCard(glasses: water, onAdd: onAddWater),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }
}

// --- Diary Screen ---
class DiaryScreen extends StatelessWidget {
  final List<FoodLogItem> foodLogs;
  final VoidCallback onAddFood;
  final Function(String) onDeleteFood;
  final Function(FoodLogItem) onEditFood;
  const DiaryScreen({super.key, required this.foodLogs, required this.onAddFood, required this.onDeleteFood, required this.onEditFood});

  @override
  Widget build(BuildContext context) {
    Map<String, List<FoodLogItem>> categorized = {
      'Breakfast': foodLogs.where((e) => e.category == 'Breakfast').toList(),
      'Lunch': foodLogs.where((e) => e.category == 'Lunch').toList(),
      'Dinner': foodLogs.where((e) => e.category == 'Dinner').toList(),
      'Snacks': foodLogs.where((e) => e.category == 'Snacks').toList(),
    };

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Catatan Harian', style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
                FloatingActionButton.small(onPressed: onAddFood, backgroundColor: Theme.of(context).colorScheme.primary, child: const Icon(Icons.add, color: Colors.white)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              children: categorized.entries.map((entry) => MealGroupCard(category: entry.key, items: entry.value, onDelete: onDeleteFood, onEdit: onEditFood)).toList(),
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }
}

// --- Recipe Hub ---
class RecipesScreen extends StatelessWidget {
  const RecipesScreen({super.key});
  static List<Recipe> recipes = [
    Recipe(title: 'Salmon Salad', kcal: '450', image: 'https://images.unsplash.com/photo-1467003909585-2f8a72700288?w=500&q=80', description: 'Fresh salmon with greens.', ingredients: ['Salmon', 'Lettuce', 'Olive oil']),
    Recipe(title: 'Veggie Bowl', kcal: '320', image: 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500&q=80', description: 'Mixed vegetables and quinoa.', ingredients: ['Quinoa', 'Carrot', 'Broccoli']),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('Resep Sehat', style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.builder(
                itemCount: recipes.length,
                itemBuilder: (context, i) => RecipeCardPremium(recipe: recipes[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecipeCardPremium extends StatelessWidget {
  final Recipe recipe;
  const RecipeCardPremium({super.key, required this.recipe});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      height: 150,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), image: DecorationImage(image: NetworkImage(recipe.image), fit: BoxFit.cover)),
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: LinearGradient(colors: [Colors.transparent, Colors.black87], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        padding: const EdgeInsets.all(15),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(recipe.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          Text('${recipe.kcal} kcal', style: const TextStyle(color: Colors.white70)),
        ]),
      ),
    );
  }
}

// --- UI Components ---
class PremiumCalorieGauge extends StatelessWidget {
  final int remaining, consumed, total;
  const PremiumCalorieGauge({super.key, required this.remaining, required this.consumed, required this.total});

  @override
  Widget build(BuildContext context) {
    double progress = (consumed / total).clamp(0.0, 1.0);
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 20),
          // Lingkaran Progres
          SizedBox(
            width: 200, height: 200,
            child: CircularProgressIndicator(
              value: progress, 
              strokeWidth: 14, 
              backgroundColor: Colors.white.withOpacity(0.2), 
              valueColor: AlwaysStoppedAnimation(Theme.of(context).colorScheme.primary), 
              strokeCap: StrokeCap.round
            ),
          ),
          const SizedBox(height: 25),
          // Angka Kalori di bawah lingkaran
          Text('$remaining', style: GoogleFonts.outfit(fontSize: 48, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
          const Text('KCAL TERSISA', style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class MacroPieTile extends StatelessWidget {
  final String label;
  final int current, target;
  final Color color;
  const MacroPieTile({super.key, required this.label, required this.current, required this.target, required this.color});

  @override
  Widget build(BuildContext context) {
    double progress = (current / target).clamp(0.0, 1.0);
    return Container(
      width: 100, padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Theme.of(context).cardColor.withOpacity(0.4), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withOpacity(0.2))),
      child: Column(children: [
        SizedBox(height: 35, width: 35, child: CircularProgressIndicator(value: progress, strokeWidth: 5, valueColor: AlwaysStoppedAnimation(color), backgroundColor: color.withOpacity(0.1))),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        Text('${current}g', style: const TextStyle(fontSize: 9)),
      ]),
    );
  }
}

class WaterGlassCard extends StatelessWidget {
  final int glasses;
  final VoidCallback onAdd;
  const WaterGlassCard({super.key, required this.glasses, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Theme.of(context).cardColor.withOpacity(0.4), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withOpacity(0.2))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$glasses / 12 gelas', style: const TextStyle(fontWeight: FontWeight.bold)),
          const Text('Target 3 Liter', style: TextStyle(fontSize: 10)),
        ]),
        IconButton(onPressed: onAdd, icon: const Icon(Icons.add_circle, color: Colors.blueAccent)),
      ]),
    );
  }
}

class MealGroupCard extends StatelessWidget {
  final String category;
  final List<FoodLogItem> items;
  final Function(String) onDelete;
  final Function(FoodLogItem) onEdit;
  const MealGroupCard({super.key, required this.category, required this.items, required this.onDelete, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    int sum = items.fold(0, (s, i) => s + i.calories);
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Theme.of(context).cardColor.withOpacity(0.5), borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(category, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('$sum kcal', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
        ]),
        const Divider(),
        ...items.map((it) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(it.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            Text('${it.calories} kcal • P: ${it.protein}g C: ${it.carbs}g F: ${it.fats}g', style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ])),
          IconButton(onPressed: () => onEdit(it), icon: Icon(Icons.edit_note, size: 18, color: Theme.of(context).colorScheme.primary)),
          IconButton(onPressed: () => onDelete(it.id), icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent)),
        ]))),
      ]),
    );
  }
}

class AddFoodSheet extends StatefulWidget {
  final Function(String, int, String, int, int, int) onAdd;
  final Function(FoodLogItem)? onEdit;
  final FoodLogItem? existingItem;
  const AddFoodSheet({super.key, required this.onAdd, this.onEdit, this.existingItem});
  @override
  State<AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends State<AddFoodSheet> {
  late TextEditingController _nc, _cc, _pc, _crbc, _fc;
  late String _cat;

  @override
  void initState() {
    super.initState();
    _nc = TextEditingController(text: widget.existingItem?.name ?? '');
    _cc = TextEditingController(text: widget.existingItem?.calories.toString() ?? '');
    _pc = TextEditingController(text: widget.existingItem?.protein.toString() ?? '0');
    _crbc = TextEditingController(text: widget.existingItem?.carbs.toString() ?? '0');
    _fc = TextEditingController(text: widget.existingItem?.fats.toString() ?? '0');
    _cat = widget.existingItem?.category ?? 'Breakfast';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: const BorderRadius.vertical(top: Radius.circular(30))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Catat Makanan Baru', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 15),
        TextField(controller: _nc, decoration: const InputDecoration(labelText: 'Nama Makanan')),
        Row(children: [
          Expanded(child: TextField(controller: _cc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kcal'))),
          const SizedBox(width: 10),
          Expanded(child: DropdownButton<String>(value: _cat, items: ['Breakfast', 'Lunch', 'Dinner', 'Snacks'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => _cat = v!))),
        ]),
        const SizedBox(height: 15),
        Row(children: [
          Expanded(child: TextField(controller: _pc, decoration: const InputDecoration(labelText: 'Protein'))),
          const SizedBox(width: 5),
          Expanded(child: TextField(controller: _crbc, decoration: const InputDecoration(labelText: 'Karbo'))),
          const SizedBox(width: 5),
          Expanded(child: TextField(controller: _fc, decoration: const InputDecoration(labelText: 'Lemak'))),
        ]),
        const SizedBox(height: 20),
        ElevatedButton(onPressed: () {
          if (widget.existingItem != null) {
            widget.onEdit!(FoodLogItem(
              id: widget.existingItem!.id,
              name: _nc.text,
              calories: int.parse(_cc.text),
              category: _cat,
              protein: int.parse(_pc.text),
              carbs: int.parse(_crbc.text),
              fats: int.parse(_fc.text),
            ));
          } else {
            widget.onAdd(_nc.text, int.parse(_cc.text), _cat, int.parse(_pc.text), int.parse(_crbc.text), int.parse(_fc.text));
          }
          Navigator.pop(context); 
        }, child: Text(widget.existingItem != null ? 'Perbarui Data' : 'Simpan ke Cloud & Perangkat')),
      ]),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  final String userName;
  final int currentGoal;
  final Function(int) onGoalUpdate;
  final Function(String) onNameUpdate;
  const ProfileScreen({super.key, required this.userName, required this.currentGoal, required this.onGoalUpdate, required this.onNameUpdate});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(25), child: Column(children: [
      CircleAvatar(radius: 50, backgroundColor: Theme.of(context).colorScheme.primary, child: const Icon(Icons.person, color: Colors.white, size: 40)),
      const SizedBox(height: 20),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(userName, style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.bold)),
        IconButton(onPressed: () {
          final c = TextEditingController(text: userName);
          showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('Edit Nama'), content: TextField(controller: c), actions: [ElevatedButton(onPressed: () { onNameUpdate(c.text); Navigator.pop(ctx); }, child: const Text('Simpan'))]));
        }, icon: const Icon(Icons.edit, size: 18)),
      ]),
      const SizedBox(height: 30),
      ListTile(
        title: const Text('Mode Gelap'),
        subtitle: Text(isDark ? 'Aktif' : 'Nonaktif'),
        trailing: Switch(
          value: isDark,
          onChanged: (val) => CaloTrackPremiumApp.of(context).toggleTheme(val),
          activeColor: Theme.of(context).colorScheme.primary,
        ),
      ),
      ListTile(title: const Text('Target Harian'), subtitle: Text('$currentGoal kcal'), trailing: const Icon(Icons.edit), onTap: () {
        final c = TextEditingController(text: currentGoal.toString());
        showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('Set Target Baru'), content: TextField(controller: c, keyboardType: TextInputType.number), actions: [ElevatedButton(onPressed: () { onGoalUpdate(int.parse(c.text)); Navigator.pop(ctx); }, child: const Text('Sinkronkan'))]));
      }),
      const SizedBox(height: 100),
    ])));
  }
}

class GlassIcon extends StatelessWidget { final IconData icon; const GlassIcon({super.key, required this.icon}); @override Widget build(BuildContext context) => CircleAvatar(backgroundColor: Theme.of(context).cardColor.withOpacity(0.3), child: Icon(icon, color: Theme.of(context).colorScheme.primary)); }
class GlassSectionTitle extends StatelessWidget { final String title; const GlassSectionTitle({super.key, required this.title}); @override Widget build(BuildContext context) => Text(title, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)); }
class CustomBottomNavBar extends StatelessWidget {
  final int selectedIndex; final Function(int) onTap;
  const CustomBottomNavBar({super.key, required this.selectedIndex, required this.onTap});
  @override Widget build(BuildContext context) => Container(margin: const EdgeInsets.all(20), height: 60, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.9), borderRadius: BorderRadius.circular(30)), child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
    IconButton(onPressed: () => onTap(0), icon: Icon(Icons.home, color: selectedIndex == 0 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant)),
    IconButton(onPressed: () => onTap(1), icon: Icon(Icons.list, color: selectedIndex == 1 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant)),
    IconButton(onPressed: () => onTap(2), icon: Icon(Icons.person, color: selectedIndex == 2 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant)),
  ]));
}
