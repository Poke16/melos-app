import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'week_grid.dart';

class ScheduleParseException implements Exception {
  const ScheduleParseException(this.message);

  final String message;

  @override
  String toString() => 'ScheduleParseException: $message';
}

class CourseScheduleParser {
  const CourseScheduleParser();

  List<CourseEntry> parse(String html) {
    final document = html_parser.parse(html);
    final schedules = document.querySelectorAll('[data-schedule]');
    if (schedules.isEmpty) {
      throw const ScheduleParseException('No supported schedule table found.');
    }

    final courses = <CourseEntry>[];
    for (final schedule in schedules) {
      final scheduleTerm = _term(schedule.attributes['data-term']);
      for (final row in schedule.querySelectorAll('tr')) {
        final name = _field(row, 'course');
        if (row.querySelector('th') != null) continue;
        final hasCourseField =
            row.querySelector('[data-field="course"], .course') != null;
        final hasCoordinates =
            row.attributes.containsKey('data-weekday') ||
            row.attributes.containsKey('data-period');
        if (!hasCourseField && !hasCoordinates) {
          if (row.text.trim().isNotEmpty) {
            throw const ScheduleParseException(
              'Schedule row does not match the supported structure.',
            );
          }
          continue;
        }

        final weekday = int.tryParse(row.attributes['data-weekday'] ?? '');
        final period = int.tryParse(row.attributes['data-period'] ?? '');
        final rowTerm = row.attributes['data-term'];
        final term = rowTerm == null ? scheduleTerm : _term(rowTerm);
        final room = _field(row, 'room');
        if (weekday == null ||
            weekday < 1 ||
            weekday > kWeekdays ||
            period == null ||
            period < 1 ||
            period > kPeriods ||
            term == null ||
            name.isEmpty ||
            room.isEmpty) {
          throw const ScheduleParseException(
            'Schedule row is missing a valid course, term, day, period, or room.',
          );
        }

        final teacher = _field(row, 'teacher');
        courses.add(
          CourseEntry(
            weekday: weekday,
            period: period,
            name: name,
            room: room,
            teacher: teacher.isEmpty ? null : teacher,
            term: term,
          ),
        );
      }
    }
    return List.unmodifiable(courses);
  }

  AcademicTerm? _term(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'first':
      case '前期':
        return AcademicTerm.first;
      case 'second':
      case '後期':
        return AcademicTerm.second;
      default:
        return null;
    }
  }

  String _field(Element row, String name) {
    final element = row.querySelector('[data-field="$name"], .$name');
    final value = element?.text ?? row.attributes['data-$name'] ?? '';
    return value.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
