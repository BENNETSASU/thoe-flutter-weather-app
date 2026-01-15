// pages/services.dart
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:gmet_weather_app/pages/climo/climo_page.dart';
import 'package:gmet_weather_app/pages/agro/agro_page.dart';
import 'package:gmet_weather_app/pages/marin/marin_page.dart';

class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A2980), Color(0xFF26D0CE)],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            const SizedBox(height: 10),
            _buildTabBar(),
            const SizedBox(height: 15),
            Expanded(child: _buildTabBarView()),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // HEADER
  // ──────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Services Dashboard',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w300,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // TAB BAR
  // ──────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(30),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: const BoxDecoration(
          color: Color(0xFF26D0CE),
          borderRadius: BorderRadius.all(Radius.circular(30)),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        tabs: const [
          Tab(text: 'Weather'),
          Tab(text: 'Agro'),
          Tab(text: 'Marine'),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // TAB BAR VIEW – just the three pages
  // ──────────────────────────────────────────────────────────────
  Widget _buildTabBarView() {
    return TabBarView(
      controller: _tabController,
      children: const [ClimoPage(), AgroPage(), MarinPage()],
    );
  }
}
