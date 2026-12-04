// CSI Hymns Book (iOS + Watch app): archive, export a signed App Store IPA, optionally
// upload it to App Store Connect / TestFlight, and report to Telegram.
// Stage commands live in ci/ios_build.sh so they can be run by hand. See ci/README.md.

pipeline {

    agent {
        label 'MacBook Pro M1 Pro — Builder'
    }

    options {
        skipDefaultCheckout()
        timestamps()
        ansiColor('xterm')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
        timeout(time: 90, unit: 'MINUTES')
    }

    parameters {
        choice(
            name: 'BRANCH',
            choices: ['main', 'dev'],
            description: 'Git branch to build (main by default: dev has no Jenkinsfile yet; the job SCM branch is */${BRANCH})'
        )
        string(
            name: 'BUILD_NUMBER_OVERRIDE',
            defaultValue: '',
            trim: true,
            description: 'Optional CFBundleVersion for this build (e.g. 38). Empty = the CURRENT_PROJECT_VERSION in the project. Passed to xcodebuild; no file is edited.'
        )
        booleanParam(
            name: 'RUN_TESTS',
            defaultValue: true,
            description: 'Run the swiftc logic checks in scripts/ (seconds, no simulator)'
        )
        booleanParam(
            name: 'DEPLOY_APP_STORE',
            defaultValue: false,
            description: 'Upload the build to App Store Connect / TestFlight (never submits for review)'
        )
        booleanParam(
            name: 'SEND_TO_TELEGRAM',
            defaultValue: true,
            description: 'Attach the IPA to the Telegram build report (only when under 50 MB)'
        )
    }

    environment {
        // Constants only. Values that change during the build (stage, results, paths) are
        // assigned with env.X = ... and must never be declared here: Jenkins would ignore them.
        SECRETS_PLIST_SOURCE = '/Users/reyzie29/.ci-secrets/csi-hymns-ios/Secrets.plist'
        LOGIN_KEYCHAIN = '/Users/reyzie29/Library/Keychains/login.keychain-db'
    }

    stages {

        stage('Checkout & Info') {
            steps {
                script {
                    env.FAILED_STAGE = 'Checkout & Info'
                    def scmVars = checkout scm
                    env.GIT_COMMIT = scmVars.GIT_COMMIT ?: ''
                    sh 'bash ci/ios_build.sh info'

                    def info = readEnvFile('build/ci/build_info.env')
                    env.VERSION_NAME = info['VERSION_NAME'] ?: ''
                    env.BUILD_CODE = info['BUILD_CODE'] ?: ''
                    env.CHANGELOG = fileExists('build/ci/changelog.txt') ? readFile('build/ci/changelog.txt').trim() : ''
                    currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.VERSION_NAME} (${env.BUILD_CODE})"
                    def shortCommit = env.GIT_COMMIT.length() > 7 ? env.GIT_COMMIT.substring(0, 7) : env.GIT_COMMIT
                    currentBuild.description = "${params.BRANCH} @ ${shortCommit}"
                }
            }
        }

        stage('Keychain Unlock') {
            steps {
                script {
                    env.FAILED_STAGE = 'Keychain Unlock'
                    def credentialBound = false
                    try {
                        withCredentials([string(credentialsId: 'macbook-keychain-password', variable: 'KEYCHAIN_PASSWORD')]) {
                            credentialBound = true
                            // Single-quoted: the password is expanded by the shell, never by Groovy.
                            sh '''
                            set +x
                            security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$LOGIN_KEYCHAIN"
                            security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$LOGIN_KEYCHAIN" >/dev/null
                            echo "Login keychain unlocked for code signing."
                            '''
                        }
                    } catch (unlockError) {
                        if (!credentialBound) {
                            env.FAILURE_REASON = 'Add Jenkins secret text credential macbook-keychain-password (MacBook login password) to enable iOS signing.'
                            error(env.FAILURE_REASON)
                        }
                        env.FAILURE_REASON = 'Could not unlock the login keychain; check the macbook-keychain-password credential.'
                        throw unlockError
                    }
                }
            }
        }

        stage('Test') {
            when {
                expression { return params.RUN_TESTS }
            }
            steps {
                script { env.FAILED_STAGE = 'Test' }
                sh 'bash ci/ios_build.sh test'
            }
        }

        stage('Archive') {
            steps {
                script { env.FAILED_STAGE = 'Archive' }
                sh 'bash ci/ios_build.sh archive'
            }
        }

        stage('Export') {
            steps {
                script {
                    env.FAILED_STAGE = 'Export'
                    sh 'bash ci/ios_build.sh export'
                    def result = readEnvFile('build/ci/export_result.env')
                    env.IPA_PATH = result['IPA_PATH'] ?: ''
                    env.IOS_RESULT = "built ${env.VERSION_NAME} (${env.BUILD_CODE}), signed by ${result['SIGNED_BY']}, IPA ${result['IPA_MB']} MB"
                }
            }
        }

        stage('Deploy App Store') {
            when {
                expression { return params.DEPLOY_APP_STORE }
            }
            steps {
                script {
                    env.FAILED_STAGE = 'Deploy App Store'
                    try {
                        sh 'bash ci/ios_build.sh upload'
                        env.APPSTORE_RESULT = "uploaded ${env.VERSION_NAME} (${env.BUILD_CODE}) to App Store Connect, processing for TestFlight (not submitted for review)"
                    } catch (uploadError) {
                        env.APPSTORE_RESULT = 'upload failed'
                        throw uploadError
                    }
                }
            }
        }

        stage('Archive Artifacts') {
            steps {
                script { env.FAILED_STAGE = 'Archive Artifacts' }
                sh 'bash ci/ios_build.sh package'
                archiveArtifacts artifacts: 'build/ci/artifacts/*', fingerprint: true, allowEmptyArchive: false
            }
        }
    }

    post {
        success {
            script { notifyTelegram('success') }
        }
        unstable {
            script { notifyTelegram('unstable') }
        }
        failure {
            script { notifyTelegram('failure') }
        }
        aborted {
            script { notifyTelegram('aborted') }
        }
        // Runs last, after the notifications above have used the workspace.
        cleanup {
            sh 'rm -f "CSI Hymns App/Secrets.plist"'
            cleanWs()
        }
    }
}

/** Reads KEY=value lines written by ci/ios_build.sh into a map. */
def readEnvFile(String path) {
    def values = [:]
    readFile(path).split('\n').each { String line ->
        def eq = line.indexOf('=')
        if (eq > 0) {
            values[line.substring(0, eq).trim()] = line.substring(eq + 1).trim()
        }
    }
    return values
}

def notifyTelegram(String status) {
    try {
        withCredentials([
            string(credentialsId: 'telegram-bot-token', variable: 'TELEGRAM_BOT_TOKEN'),
            string(credentialsId: 'telegram-chat-id', variable: 'TELEGRAM_CHAT_ID')
        ]) {
            withEnv(notifyEnv(status)) {
                sh '''
                export PATH="/opt/homebrew/bin:/usr/bin:/bin"
                python3 ci/notify_telegram.py
                '''
            }
        }
    } catch (Exception telegramError) {
        echo "Telegram notification failed: ${telegramError}"
    }
}

/** Build results for ci/notify_telegram.py, passed per call (see the environment{} note). */
def notifyEnv(String status) {
    def succeeded = status == 'success'
    def appStoreResult = env.APPSTORE_RESULT ?: (params.DEPLOY_APP_STORE ? 'not uploaded (build stopped earlier)' : 'skipped (DEPLOY_APP_STORE off)')
    return [
        "BUILD_STATUS=${status}",
        'APP_NAME=CSI Hymns Book (iOS)',
        "VERSION_NAME=${env.VERSION_NAME ?: ''}",
        "BUILD_CODE=${env.BUILD_CODE ?: ''}",
        "BRANCH=${params.BRANCH}",
        "GIT_COMMIT=${env.GIT_COMMIT ?: ''}",
        "IOS_RESULT=${env.IOS_RESULT ?: 'not built'}",
        "APPSTORE_RESULT=${appStoreResult}",
        "FAILED_STAGE=${succeeded ? '' : (env.FAILED_STAGE ?: '')}",
        "FAILURE_REASON=${succeeded ? '' : (env.FAILURE_REASON ?: '')}",
        "CHANGELOG=${env.CHANGELOG ?: ''}",
        "ATTACH_FILES=${succeeded ? (env.IPA_PATH ?: '') : ''}",
        "SEND_FILES=${params.SEND_TO_TELEGRAM}",
    ]
}
