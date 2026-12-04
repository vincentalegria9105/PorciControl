import 'package:flutter/material.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static const Color forest = Color(0xFF173F35);
  static const Color gold = Color(0xFFD6A84F);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PorciControl', style: TextStyle(fontWeight: FontWeight.w800)),
            Text(
              'Tu granja, tus números, bajo control',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notificaciones',
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Resumen de la granja',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: forest),
            ),
            const SizedBox(height: 5),
            Text(
              'Controla lo importante desde un solo lugar.',
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 18),
            const Row(
              children: [
                Expanded(child: _MetricCard(title: 'Animales', value: '0', icon: Icons.pets_rounded)),
                SizedBox(width: 12),
                Expanded(child: _MetricCard(title: 'Lotes activos', value: '0', icon: Icons.groups_2_rounded)),
              ],
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Expanded(child: _MetricCard(title: 'Alimento', value: '0 kg', icon: Icons.grass_rounded)),
                SizedBox(width: 12),
                Expanded(child: _MetricCard(title: 'Balance', value: '\$0.00', icon: Icons.account_balance_wallet_rounded)),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'Módulos de trabajo',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: forest),
            ),
            const SizedBox(height: 12),
            const _ModuleTile(icon: Icons.pets_rounded, title: 'Lotes y animales', subtitle: 'Altas, bajas, pesos y seguimiento'),
            const _ModuleTile(icon: Icons.restaurant_rounded, title: 'Alimentación', subtitle: 'Raciones, entregas y consumo real'),
            const _ModuleTile(icon: Icons.inventory_2_rounded, title: 'Inventario', subtitle: 'Existencias de alimento e insumos'),
            const _ModuleTile(icon: Icons.shopping_cart_rounded, title: 'Compras y gastos', subtitle: 'Entradas, costos y movimientos'),
            const _ModuleTile(icon: Icons.point_of_sale_rounded, title: 'Ventas', subtitle: 'Ventas individuales y por lote'),
            const _ModuleTile(icon: Icons.query_stats_rounded, title: 'Finanzas e informes', subtitle: 'Costos, ingresos y ganancias'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFE9EFEA),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                children: [
                  Icon(Icons.cloud_off_rounded, color: forest),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Modo local preparado como objetivo: tus registros deberán estar disponibles sin internet y sincronizarse al recuperar conexión.',
                      style: TextStyle(fontSize: 12, height: 1.4, color: forest),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.pets_rounded), label: 'Granja'),
          NavigationDestination(icon: Icon(Icons.inventory_2_rounded), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'Más'),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.value, required this.icon});

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: DashboardScreen.gold, size: 22),
            const SizedBox(height: 12),
            Text(value, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: DashboardScreen.forest)),
            const SizedBox(height: 3),
            Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ],
        ),
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE9EFEA),
          foregroundColor: DashboardScreen.forest,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {},
      ),
    );
  }
}
