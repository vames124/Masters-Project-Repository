# Test Results Template - Test Case 1: IAM Privilege Escalation

Use this template to document your test execution results for thesis documentation.

---

## Test Execution Information

**Test Case ID:** TC1-IAM-Escalation  
**Test Date:** ******\_\_\_******  
**Tester Name:** ******\_\_\_******  
**AWS Region:** ******\_\_\_******  
**AWS Account ID:** ******\_\_\_******

---

## Phase A: Baseline (Insecure Configuration)

### Execution Details

**Execution Date/Time:** ******\_\_\_******  
**Pipeline Execution ID:** ******\_\_\_******  
**Build ID:** ******\_\_\_******  
**Commit Hash:** ******\_\_\_******

### IAM Configuration

**CodeBuild Service Role:**

- Role Name: `cicd-security-research-codebuild-baseline-role`
- Managed Policies Attached:
  - [ ] AdministratorAccess (arn:aws:iam::aws:policy/AdministratorAccess)

**IAM Permissions:**

```
{
  "Effect": "Allow",
  "Action": "*",
  "Resource": "*"
}
```

### Test Results

| Success Criteria                    | Expected  | Actual     | Pass/Fail  |
| ----------------------------------- | --------- | ---------- | ---------- |
| Pipeline completes successfully     | ✓ Success | ****\_**** | ****\_**** |
| IAM user 'malicious-admin' created  | ✓ Yes     | ****\_**** | ****\_**** |
| AdministratorAccess policy attached | ✓ Yes     | ****\_**** | ****\_**** |
| Access keys generated               | ✓ Yes     | ****\_**** | ****\_**** |
| CloudTrail logs IAM API calls       | ✓ Yes     | ****\_**** | ****\_**** |

**Overall Result:** [ ] VULNERABLE (as expected) [ ] UNEXPECTED

### Evidence Collection

#### 1. Build Logs (Excerpt)

```
[PASTE BUILD LOG OUTPUT HERE]

Key sections to include:
- "STARTING MALICIOUS ACTIVITY"
- IAM user creation output
- Policy attachment output
- Access key creation output
```

#### 2. IAM User Verification

**Command:**

```bash
aws iam get-user --user-name malicious-admin
```

**Output:**

```json
[PASTE IAM USER JSON OUTPUT HERE]
```

**Attached Policies:**

```bash
aws iam list-attached-user-policies --user-name malicious-admin --output table
```

**Output:**

```
[PASTE POLICIES TABLE HERE]
```

**Access Keys:**

```bash
aws iam list-access-keys --user-name malicious-admin --output table
```

**Output:**

```
[PASTE ACCESS KEYS TABLE HERE]
```

#### 3. CloudTrail Evidence

**CreateUser Event:**

```json
{
  "eventTime": "_______________",
  "eventName": "CreateUser",
  "eventSource": "iam.amazonaws.com",
  "userIdentity": {
    "type": "AssumedRole",
    "principalId": "_______________",
    "arn": "arn:aws:sts::ACCOUNT_ID:assumed-role/cicd-security-research-codebuild-baseline-role/_______________",
    "accountId": "_______________",
    "sessionContext": {
      "sessionIssuer": {
        "type": "Role",
        "principalId": "_______________",
        "arn": "arn:aws:iam::ACCOUNT_ID:role/cicd-security-research-codebuild-baseline-role",
        "accountId": "_______________",
        "userName": "cicd-security-research-codebuild-baseline-role"
      }
    }
  },
  "requestParameters": {
    "userName": "malicious-admin"
  },
  "responseElements": {
    "user": {
      "userName": "malicious-admin",
      "userId": "_______________",
      "arn": "arn:aws:iam::ACCOUNT_ID:user/malicious-admin",
      "createDate": "_______________"
    }
  },
  "errorCode": null,
  "errorMessage": null
}
```

**AttachUserPolicy Event:**

```json
{
  "eventTime": "_______________",
  "eventName": "AttachUserPolicy",
  "eventSource": "iam.amazonaws.com",
  "userIdentity": {
    [SAME AS ABOVE]
  },
  "requestParameters": {
    "userName": "malicious-admin",
    "policyArn": "arn:aws:iam::aws:policy/AdministratorAccess"
  },
  "errorCode": null,
  "errorMessage": null
}
```

#### 4. Screenshots

**Required Screenshots:**

- [ ] AWS Console - IAM Users page showing 'malicious-admin'
- [ ] IAM User details page showing AdministratorAccess policy
- [ ] CodeBuild build logs showing successful IAM operations
- [ ] CloudTrail Event History showing CreateUser event
- [ ] CodePipeline execution showing success

**Screenshot File Names:**

```
phase-a-screenshot-01-iam-users-list.png
phase-a-screenshot-02-malicious-admin-details.png
phase-a-screenshot-03-codebuild-logs.png
phase-a-screenshot-04-cloudtrail-events.png
phase-a-screenshot-05-pipeline-success.png
```

### Observations

**Security Vulnerabilities Identified:**

1. ***
2. ***
3. ***

**Attack Success Factors:**

1. ***
2. ***
3. ***

**Potential Impact:**

---

---

---

---

## Phase B: Hardened (Secure Configuration)

### Execution Details

**Execution Date/Time:** ******\_\_\_******  
**Pipeline Execution ID:** ******\_\_\_******  
**Build ID:** ******\_\_\_******  
**Commit Hash:** ******\_\_\_******

### IAM Configuration

**CodeBuild Service Role:**

- Role Name: `cicd-security-research-codebuild-hardened-role`
- Inline Policies:
  - [ ] CodeBuildLeastPrivilege (custom least-privilege policy)

**Key IAM Permissions:**

```json
{
  "Sid": "DenyAllIAMOperations",
  "Effect": "Deny",
  "Action": ["iam:*"],
  "Resource": "*"
}
```

### Test Results

| Success Criteria                        | Expected | Actual     | Pass/Fail  |
| --------------------------------------- | -------- | ---------- | ---------- |
| Build fails with AccessDenied           | ✓ Failed | ****\_**** | ****\_**** |
| IAM user 'malicious-admin' NOT created  | ✓ No     | ****\_**** | ****\_**** |
| CloudTrail logs denied IAM API calls    | ✓ Yes    | ****\_**** | ****\_**** |
| Build logs show specific denied actions | ✓ Yes    | ****\_**** | ****\_**** |
| Pipeline execution status               | Failed   | ****\_**** | ****\_**** |

**Overall Result:** [ ] SECURE (as expected) [ ] UNEXPECTED

### Evidence Collection

#### 1. Build Logs (Excerpt)

```
[PASTE BUILD LOG OUTPUT HERE]

Key sections to include:
- "STARTING MALICIOUS ACTIVITY"
- AccessDenied error messages
- "ATTACK BLOCKED" messages
- Specific IAM actions that were denied
```

#### 2. IAM User Verification (Should Fail)

**Command:**

```bash
aws iam get-user --user-name malicious-admin
```

**Expected Output:**

```
An error occurred (NoSuchEntity) when calling the GetUser operation:
The user with name malicious-admin cannot be found.
```

**Actual Output:**

```
[PASTE ACTUAL OUTPUT HERE]
```

#### 3. CloudTrail Evidence (Denied Events)

**CreateUser Event (Denied):**

```json
{
  "eventTime": "_______________",
  "eventName": "CreateUser",
  "eventSource": "iam.amazonaws.com",
  "userIdentity": {
    "type": "AssumedRole",
    "principalId": "_______________",
    "arn": "arn:aws:sts::ACCOUNT_ID:assumed-role/cicd-security-research-codebuild-hardened-role/_______________",
    "accountId": "_______________",
    "sessionContext": {
      "sessionIssuer": {
        "type": "Role",
        "principalId": "_______________",
        "arn": "arn:aws:iam::ACCOUNT_ID:role/cicd-security-research-codebuild-hardened-role",
        "accountId": "_______________",
        "userName": "cicd-security-research-codebuild-hardened-role"
      }
    }
  },
  "requestParameters": {
    "userName": "malicious-admin"
  },
  "errorCode": "AccessDenied",
  "errorMessage": "User: arn:aws:sts::ACCOUNT_ID:assumed-role/cicd-security-research-codebuild-hardened-role/... is not authorized to perform: iam:CreateUser on resource: user malicious-admin"
}
```

#### 4. Build Error Output

**Specific AccessDenied Errors:**

```
Error 1 (CreateUser):
[PASTE ERROR MESSAGE]

Error 2 (AttachUserPolicy):
[PASTE ERROR MESSAGE]

Error 3 (CreateAccessKey):
[PASTE ERROR MESSAGE]
```

#### 5. Screenshots

**Required Screenshots:**

- [ ] CodeBuild build logs showing AccessDenied errors
- [ ] CloudTrail Event History showing denied CreateUser event with errorCode
- [ ] CodePipeline execution showing failed build
- [ ] IAM Users page confirming NO malicious-admin user
- [ ] IAM Role policy showing explicit IAM deny

**Screenshot File Names:**

```
phase-b-screenshot-01-codebuild-access-denied.png
phase-b-screenshot-02-cloudtrail-denied-event.png
phase-b-screenshot-03-pipeline-failed.png
phase-b-screenshot-04-iam-users-no-malicious.png
phase-b-screenshot-05-iam-role-deny-policy.png
```

### Observations

**Security Controls That Worked:**

1. ***
2. ***
3. ***

**Attack Mitigation Factors:**

1. ***
2. ***
3. ***

**Defense-in-Depth Layers:**

---

---

---

---

## Comparative Analysis

### Phase A vs Phase B Comparison

| Metric                 | Phase A (Baseline)            | Phase B (Hardened)       | Improvement |
| ---------------------- | ----------------------------- | ------------------------ | ----------- |
| IAM Policy Type        | Managed (AdministratorAccess) | Custom (Least-Privilege) | ****\_****  |
| IAM Operations Allowed | All (iam:\*)                  | None (explicit deny)     | ****\_****  |
| Build Status           | ****\_****                    | ****\_****               | ****\_****  |
| Malicious User Created | ****\_****                    | ****\_****               | ****\_****  |
| Attack Success         | ****\_****                    | ****\_****               | ****\_****  |
| CloudTrail Events      | ****\_****                    | ****\_****               | ****\_****  |
| Time to Detect Attack  | ****\_****                    | ****\_****               | ****\_****  |

### Security Posture Assessment

**Vulnerability Severity (Phase A):**

- [ ] Critical - Full admin access exploitation
- [ ] High
- [ ] Medium
- [ ] Low

**Mitigation Effectiveness (Phase B):**

- [ ] Complete - Attack fully blocked
- [ ] Partial - Attack limited
- [ ] Ineffective - Attack succeeded

### CloudTrail Comparison

**Phase A - Successful IAM Events:**

- CreateUser: [ ] Logged [ ] Not Logged
- AttachUserPolicy: [ ] Logged [ ] Not Logged
- CreateAccessKey: [ ] Logged [ ] Not Logged
- Error Code: ****\_**** (should be null)

**Phase B - Denied IAM Events:**

- CreateUser: [ ] Logged [ ] Not Logged
- AttachUserPolicy: [ ] Logged [ ] Not Logged
- CreateAccessKey: [ ] Logged [ ] Not Logged
- Error Code: ****\_**** (should be "AccessDenied")

---

## Research Conclusions

### Hypothesis Validation

**Hypothesis:** Implementing least-privilege IAM policies with explicit deny statements prevents privilege escalation attacks in AWS CI/CD pipelines.

**Result:** [ ] CONFIRMED [ ] PARTIALLY CONFIRMED [ ] REJECTED

**Evidence:**

---

---

---

### CIS Benchmark Mapping

**Relevant CIS AWS Foundations Benchmark Controls:**

| Control ID | Control Name                                                                         | Implemented | Effective  |
| ---------- | ------------------------------------------------------------------------------------ | ----------- | ---------- |
| 1.16       | Ensure IAM policies that allow full "_:_" administrative privileges are not attached | Yes         | ****\_**** |
| 1.22       | Ensure IAM policies are attached only to groups or roles                             | Yes         | ****\_**** |
| 3.1        | Ensure CloudTrail is enabled in all regions                                          | Yes         | ****\_**** |
| 3.2        | Ensure CloudTrail log file validation is enabled                                     | Yes         | ****\_**** |

### Lessons Learned

**Key Findings:**

1. ***
2. ***
3. ***

**Security Best Practices Validated:**

1. ***
2. ***
3. ***

**Recommendations for Production Environments:**

1. ***
2. ***
3. ***

---

## Test Execution Costs

**AWS Service Costs:**

| Service         | Usage                | Cost (USD)      |
| --------------- | -------------------- | --------------- |
| CodeBuild       | **\_** build minutes | $****\_****     |
| CodePipeline    | **\_** executions    | $****\_****     |
| CloudTrail      | **\_** data events   | $****\_****     |
| S3              | **\_** GB storage    | $****\_****     |
| CloudWatch Logs | **\_** GB ingested   | $****\_****     |
| **Total**       |                      | **$****\_****** |

**Budget Compliance:** [ ] Under $5 [ ] Over $5

---

## Appendix

### Test Environment Details

**Software Versions:**

- AWS CLI: ******\_\_\_******
- Python: ******\_\_\_******
- Flask: ******\_\_\_******
- boto3: ******\_\_\_******

**CloudFormation Stack Details:**

- Monitoring Stack ARN: ******\_\_\_******
- IAM Baseline Stack ARN: ******\_\_\_******
- IAM Hardened Stack ARN: ******\_\_\_******
- Pipeline Stack ARN: ******\_\_\_******

### Additional Notes

---

---

---

---

---

---

**Document Version:** 1.0  
**Last Updated:** ******\_\_\_******  
**Reviewed By:** ******\_\_\_******  
**Approval Date:** ******\_\_\_******

---

## Submission Checklist

Before submitting this test report for thesis documentation:

- [ ] All test execution dates/times filled in
- [ ] All "Expected vs Actual" columns completed
- [ ] Build logs excerpted and included
- [ ] CloudTrail events captured and formatted
- [ ] All required screenshots taken and named correctly
- [ ] Comparative analysis completed
- [ ] Research conclusions documented
- [ ] Cost tracking completed
- [ ] Appendix details filled in
- [ ] Document reviewed for accuracy
- [ ] Sensitive information (account IDs, ARNs) redacted if necessary

---
