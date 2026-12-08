enum AssistantAnswer {
  yes,
  no;

  String wordFor(String languageCode) => switch ((this, languageCode)) {
    (AssistantAnswer.yes, 'fr') => 'oui',
    (AssistantAnswer.no, 'fr') => 'non',
    (AssistantAnswer.yes, _) => 'yes',
    (AssistantAnswer.no, _) => 'no',
  };
}
