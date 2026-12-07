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
            description: 'Optional CFBundleVersion for this build (e.g. 38). Empty = picked by AUTO_BUILD_NUMBER. Passed to xcodebuild; no file is edited.'
        )
        booleanParam(
            name: 'AUTO_BUILD_NUMBER',
            defaultValue: true,
            description: 'Use the next build number App Store Connect has not seen (needs the app-store-connect-api-key credential; never lower than the project). Off = CURRENT_PROJECT_VERSION in the project'
        )
        booleanParam(
            name: 'RUN_TESTS',
            defaultValue: true,
            description: 'Run the swiftc logic checks in scripts/ and the XCTest unit tests (simulator, a few minutes)'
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
                    env.PROJECT_BUILD_CODE = info['PROJECT_BUILD_CODE'] ?: env.BUILD_CODE
                    env.CHANGELOG = fileExists('build/ci/changelog.txt') ? readFile('build/ci/changelog.txt').trim() : ''
                    currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.VERSION_NAME} (${env.BUILD_CODE})"
                    def shortCommit = env.GIT_COMMIT.length() > 7 ? env.GIT_COMMIT.substring(0, 7) : env.GIT_COMMIT
                    currentBuild.description = "${params.BRANCH} @ ${shortCommit}"
                }
            }
        }

        stage('Store Check') {
            steps {
                script {
                    env.FAILED_STAGE = 'Store Check'
                    def picked = storePreflight(androidPackage: '', iosBundleId: 'com.reyzie.hymns',
                        version: env.VERSION_NAME, repoCode: env.PROJECT_BUILD_CODE, override: params.BUILD_NUMBER_OVERRIDE,
                        gemfile: "${env.WORKSPACE}/ci/Gemfile", bundlePath: '/Users/reyzie29/.ci-cache/bundle',
                        tagPrefix: 'csi-', notesFile: 'build/ci/changelog.txt')
                    env.BUILD_NOTE = picked.BUILD_NOTE ?: ''
                    env.RELEASE_NOTES = picked.RELEASE_NOTES ?: ''
                    if (picked.BUILD_CODE != env.BUILD_CODE) {
                        sh "bash ci/ios_build.sh set-build '${picked.BUILD_CODE}'"
                        env.BUILD_CODE = picked.BUILD_CODE
                    }
                    currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.VERSION_NAME} (${env.BUILD_CODE})"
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
                        withOptionalFile('app-store-connect-api-key', 'ASC_API_KEY') {
                            sh 'bash ci/ios_build.sh upload'
                        }
                        env.APPSTORE_RESULT = "uploaded ${env.VERSION_NAME} (${env.BUILD_CODE}) to App Store Connect, processing for TestFlight (not submitted for review)"
                        def tagResult = tagRelease('csi-', 'ios', env.VERSION_NAME, env.BUILD_CODE,
                            "CSI Hymns Book ${env.VERSION_NAME} (${env.BUILD_CODE}) uploaded to App Store Connect")
                        env.RELEASE_TAGS = tagResult.tag ?: ''
                        env.TAG_NOTES = tagResult.note ?: ''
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
            script { writeLogTail(); notifyTelegram('unstable') }
        }
        failure {
            script { writeLogTail(); notifyTelegram('failure') }
        }
        aborted {
            script { writeLogTail(); notifyTelegram('aborted') }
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
        "CHANGELOG=${env.RELEASE_NOTES ?: (env.CHANGELOG ?: '')}",
        "NOTES=${[env.BUILD_NOTE, env.TAG_NOTES].findAll { it }.join('\\n')}",
        "RELEASE_TAG=${env.RELEASE_TAGS ?: ''}",
        "LOG_TAIL_FILE=${succeeded ? '' : 'build/ci/log_tail.txt'}",
        "ATTACH_FILES=${succeeded ? (env.IPA_PATH ?: '') : ''}",
        "SEND_FILES=${params.SEND_TO_TELEGRAM}",
    ]
}

// ---- Store helpers: the same block in every app pipeline (scripts in ci/, see ci/README.md) ----

/**
 * Store Check: read the build numbers Google Play / App Store Connect already have (read-only), pick this
 * build's number and write the release notes. Stops the build now when the requested upload would be refused.
 * app: androidPackage, iosBundleId (either may be ''), version, repoCode, override, gemfile, bundlePath, tagPrefix.
 * Returns BUILD_CODE, BUILD_NOTE, RELEASE_NOTES.
 */
Map storePreflight(Map app) {
    def picked = [:]
    withOptionalFile('google-play-service-account', 'PLAY_JSON_KEY') {
        withOptionalFile('app-store-connect-api-key', 'ASC_API_KEY') {
            withEnv([
                "STORE_ANDROID_PACKAGE=${app.androidPackage ?: ''}",
                "STORE_IOS_BUNDLE_ID=${app.iosBundleId ?: ''}",
                "VERSION_NAME=${app.version}",
                "REPO_CODE=${app.repoCode}",
                "BUILD_NUMBER_OVERRIDE=${app.override ?: ''}",
                "AUTO_BUILD_NUMBER=${params.AUTO_BUILD_NUMBER}",
                "DEPLOY_PLAY=${params.DEPLOY_PLAY ?: false}",
                "DEPLOY_APP_STORE=${params.DEPLOY_APP_STORE ?: false}",
                "BUNDLE_GEMFILE=${app.gemfile}",
                "BUNDLE_PATH=${app.bundlePath}",
            ]) {
                def status = sh(script: 'bash ci/store_preflight.sh', returnStatus: true)
                picked = readKeyValues('build/ci/build_number.env')
                if (status == 2) {
                    error("Stopped before building: ${picked.BUILD_NOTE}")
                }
                if (status != 0 || !picked.BUILD_CODE) {
                    error('Store check failed (see log)')
                }
            }
        }
    }
    def language = readKeyValues('build/ci/store.env').PLAY_LANGUAGE ?: 'en-US'
    sh """python3 ci/release_notes.py --tag-prefix '${app.tagPrefix}' --out build/ci/release_notes.txt \\
        --play-dir build/ci/play-metadata --language '${language}' --code '${picked.BUILD_CODE}' \\
        ${app.notesFile ? "--from-file '${app.notesFile}'" : ''}"""
    picked.RELEASE_NOTES = readFile('build/ci/release_notes.txt').trim()
    return picked
}

/** Runs body with the file credential bound when it exists, and without it when it does not. */
void withOptionalFile(String credentialId, String variable, Closure body) {
    def bound = false
    try {
        withCredentials([file(credentialsId: credentialId, variable: variable)]) {
            bound = true
            body()
        }
    } catch (err) {
        if (bound || err.toString().contains('FlowInterruptedException')) {
            throw err
        }
        echo "Credential ${credentialId} not available; continuing without it"
        body()
    }
}

Map readKeyValues(String path) {
    def values = [:]
    if (!fileExists(path)) {
        return values
    }
    readFile(path).split('\n').each { String line ->
        def eq = line.indexOf('=')
        if (eq > 0) {
            values[line.substring(0, eq).trim()] = line.substring(eq + 1).trim()
        }
    }
    return values
}

/**
 * Tag the built commit after a store upload, e.g. ykc-android-v1.1.2-8 (best effort: never fails the build).
 * Returns [tag: name] or [note: why not].
 */
Map tagRelease(String tagPrefix, String platform, String version, String code, String what) {
    def tag = "${tagPrefix}${platform}-v${version}-${code}"
    def status = sh(script: "bash ci/tag_release.sh '${tag}' '${what} by Jenkins #${env.BUILD_NUMBER}'", returnStatus: true)
    return status == 0 ? [tag: tag] : [note: "Could not push tag ${tag}"]
}

/**
 * Last console lines for the Telegram failure report. Needs the script approvals for RunWrapper.getRawBuild
 * and Run.getLog(int) (Manage Jenkins > In-process Script Approval); without them the report has no excerpt.
 */
void writeLogTail() {
    try {
        def lines = currentBuild.rawBuild.getLog(80)
        writeFile file: 'build/ci/log_tail.txt', text: lines.join('\n')
    } catch (err) {
        echo "No log excerpt for Telegram: ${err.getMessage()}"
    }
}
