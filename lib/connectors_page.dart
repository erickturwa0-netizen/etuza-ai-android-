// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'agent_tools_page.dart';
import 'whatsapp_group_agent_page.dart';

class ConnectorsPage extends StatelessWidget {
  const ConnectorsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connectors',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151B2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF303A54)),
            ),
            child: const Row(
              children: [
                Icon(Icons.hub_outlined,
                    color: Color(0xFF9A91FF), size: 30),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Unganisha huduma zako',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      SizedBox(height: 4),
                      Text(
                        'Weka connectors sehemu moja. ETUZA AI hutumia ruhusa za akaunti ulizounganisha.',
                        style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                            height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Messaging connectors',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _ConnectorCard(
            icon: Icons.send_rounded,
            iconColor: const Color(0xFF54B7E8),
            title: 'Telegram Bot',
            subtitle:
                'Unganisha bot kupitia BotFather. Tumia tools za Telegram kutuma ujumbe, kusoma updates na kufanya kazi kwenye group ambako bot imeongezwa.',
            status: 'Telegram toolkit • Composio',
            buttonText: 'Unganisha Telegram',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AgentToolsPage(
                initialQuery:
                    'Telegram bot get bot info, get chat details, send messages and manage group operations',
                initialToolkit: 'telegram',
              ),
            )),
          ),
          const SizedBox(height: 10),
          _ConnectorCard(
            icon: Icons.chat_bubble_outline_rounded,
            iconColor: const Color(0xFF53D18C),
            title: 'WhatsApp Group Agent',
            subtitle:
                'Agent uliyoanza kuunda. Kwa sasa bado ni Demo Mode; haijaunganishwa na akaunti halisi ya WhatsApp.',
            status: 'Demo mode • live transport haijawekwa',
            buttonText: 'Fungua WhatsApp Agent',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const WhatsAppGroupAgentPage(),
            )),
          ),
          const SizedBox(height: 20),
          const Text('Universal tool calling',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _ConnectorCard(
            icon: Icons.build_circle_outlined,
            iconColor: const Color(0xFFB7A7FF),
            title: '1,500+ App Integrations',
            subtitle:
                'Tafuta tool kwa kazi unayotaka. Composio hupata schemas, connection links na utekelezaji wa zana zinazohitajika bila kupakia katalogi yote.',
            status: 'Dynamic discovery • Composio',
            buttonText: 'Fungua ETUZA Tools',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AgentToolsPage(),
            )),
          ),
          const SizedBox(height: 12),
          const Text(
            'Telegram connector hii inaunganisha Telegram Bot pekee, si akaunti binafsi ya Telegram. Tengeneza bot kupitia @BotFather, kisha iunganishe kupitia ukurasa salama wa Composio. Ili ifanye kazi kwenye group, ongeza bot kwenye group na upe admin rights zinazohitajika. WhatsApp bado Demo Mode hadi transport ya live na QR pairing viunganishwe.',
            style: TextStyle(
                color: Colors.white54, fontSize: 11, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _ConnectorCard extends StatelessWidget {
  const _ConnectorCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.buttonText,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String status;
  final String buttonText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xFF151B2B),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: iconColor.withValues(alpha: .14),
                    child: Icon(icon, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(subtitle,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 12, height: 1.4)),
              const SizedBox(height: 8),
              Text(status,
                  style: TextStyle(
                      color: iconColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: onTap,
                  child: Text(buttonText),
                ),
              ),
            ],
          ),
        ),
      );
}
