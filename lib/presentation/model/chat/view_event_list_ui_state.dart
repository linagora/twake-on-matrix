import 'package:equatable/equatable.dart';

abstract class ViewEventListUIState with EquatableMixin {
  @override
  List<Object?> get props => [];
}

class ViewEventListInitial extends ViewEventListUIState {
  @override
  List<Object?> get props => [];
}

class ViewEventListLoading extends ViewEventListUIState {
  final bool keepsCachedEvents;

  ViewEventListLoading({this.keepsCachedEvents = false});

  @override
  List<Object?> get props => [keepsCachedEvents];
}

class ViewEventListSuccess extends ViewEventListUIState {
  @override
  List<Object?> get props => [];
}

class ViewEventListFailure extends ViewEventListUIState {
  final bool hasCachedEvents;

  ViewEventListFailure({required this.hasCachedEvents});

  @override
  List<Object?> get props => [hasCachedEvents];
}
