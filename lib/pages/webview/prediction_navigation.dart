import 'package:yuri/utils/prediction_square.dart';

/// Keeps App links emitted by the official activity out of native routes.
bool isPredictionAppNavigation({
  required Uri current,
  required Uri destination,
}) =>
    PredictionSquare.isOfficialUrl(current) && destination.scheme == 'bilibili';
