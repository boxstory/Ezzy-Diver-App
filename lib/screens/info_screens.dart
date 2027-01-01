import 'package:material_ui/material_ui.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('About EZZYGO Delivery')),
        body: const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Text(
            'EZZYGO Delivery is a forward-thinking logistics partner dedicated to providing seamless, reliable, and efficient delivery services. Our motto, "WAY WISHES REACH YOU," represents our commitment to connecting businesses with their customers through timely and careful handling of every package.\n\n'
            'Our app for drivers is designed to streamline the delivery process, providing all the necessary information at your fingertips. From assigned tasks to delivery confirmation, EZZY makes every step of the journey easier.',
          ),
        ),
      );
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Terms of Service')),
        body: const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Text(
            'Welcome to EZZYGO Delivery. By using our driver application, you agree to these terms of service.\n\n'
            '1. Driver Responsibilities: You agree to handle all packages with care, follow the specified delivery instructions, and complete deliveries within the designated timeframes.\n\n'
            '2. Vehicle Maintenance: You are responsible for ensuring your delivery vehicle is in safe, working condition and properly insured.\n\n'
            '3. Confidentiality: All customer and order information is confidential and must not be shared.\n\n'
            '4. Conduct: We expect all drivers to maintain a professional and courteous demeanor when interacting with customers and the public.',
          ),
        ),
      );
}
