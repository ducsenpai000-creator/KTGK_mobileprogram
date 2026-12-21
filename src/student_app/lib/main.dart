import 'package:flutter/material.dart';
import 'screens/exam_list_screen.dart';
import 'theme/app_colors.dart';

void main() {
  runApp(const ToeicStudentApp());
}

class ToeicStudentApp extends StatelessWidget {
  const ToeicStudentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TOEIC Reading - Sinh viên',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: AppColors.brandPrimary,
        scaffoldBackgroundColor: AppColors.bgCanvas,
      ),
      home: const ExamListScreen(),
    );
  }
}
