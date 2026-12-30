## ADDED Requirements

### Requirement: Welcome offers Google and email
The application SHALL open signed-out people on a welcome screen with Google sign-in, account creation, and email sign-in.

#### Scenario: Google is not configured
- **WHEN** the build has no Google client ID
- **THEN** pressing the Google button says that it is unavailable, and email remains available

### Requirement: Registration asks one question at a time
The application SHALL ask for email, password, and name on separate steps and send them together after the last step.

#### Scenario: Answer is incomplete
- **WHEN** the current answer cannot be accepted
- **THEN** Continue is disabled, and the keyboard's done key shows what is missing

#### Scenario: Person goes back
- **WHEN** Back is used after the first step
- **THEN** the previous step opens with its answer kept

### Requirement: Pending confirmation survives a restart
The application SHALL keep a pending registration or reset in secure storage until it is completed, abandoned, or expired.

#### Scenario: Application restarts before confirmation
- **WHEN** the application opens with a pending registration
- **THEN** it shows the code screen for that address

### Requirement: Session and pairing decide the destination
The application SHALL open pairing for people without an active Space and Home for those with one.

#### Scenario: Unpaired person signs in
- **WHEN** sign-in succeeds without an active pairing
- **THEN** the pairing screen opens and no Space is created

#### Scenario: Paired person signs in
- **WHEN** sign-in succeeds with an active Space
- **THEN** Home opens
