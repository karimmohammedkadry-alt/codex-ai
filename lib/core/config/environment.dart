enum AppEnvironment { development, staging, production }

AppEnvironment parseEnvironment(String value) {
  switch (value.toLowerCase().trim()) {
    case 'production':
      return AppEnvironment.production;
    case 'staging':
      return AppEnvironment.staging;
    default:
      return AppEnvironment.development;
  }
}
