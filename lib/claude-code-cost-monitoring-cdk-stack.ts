import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import { AwsCustomResource, AwsCustomResourcePolicy, PhysicalResourceId } from 'aws-cdk-lib/custom-resources';
import * as iam from 'aws-cdk-lib/aws-iam';

export class ClaudeCodeCostMonitoringCdkStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    const region = cdk.Stack.of(this).region;

    // Parameters and context
    const userNameParam = new cdk.CfnParameter(this, 'UserName', {
      type: 'String',
      default: '',
      description: 'Optional: single username to deploy for. If empty, uses context userList.'
    });

    const contextUserList = this.node.tryGetContext('userList') as string[] | undefined;
    const appName = (this.node.tryGetContext('appName') as string) ?? 'ClaudeCode';
    const environment = (this.node.tryGetContext('environment') as string) ?? 'production';
    const sourceModelId = (this.node.tryGetContext('sourceModelId') as string) ?? 'anthropic.claude-sonnet-4-20250514-v1:0';

    const users: string[] = (userNameParam.valueAsString !== ''
      ? [userNameParam.valueAsString]
      : (contextUserList && contextUserList.length > 0 ? contextUserList : [])) as unknown as string[];

    if (users.length === 0) {
      new cdk.CfnOutput(this, 'Info', { value: 'No users specified. Provide --parameters UserName=<name> or context userList.' });
      return;
    }

    const sourceModelArn = cdk.Fn.sub('arn:${AWS::Partition}:bedrock:${AWS::Region}::foundation-model/${ModelId}', {
      ModelId: sourceModelId,
    });

    // IAM policy for custom resources
    const customResourcePolicy = AwsCustomResourcePolicy.fromStatements([
      new iam.PolicyStatement({
        actions: [
          'bedrock:CreateInferenceProfile',
          'bedrock:DeleteInferenceProfile',
          'bedrock:TagResource'
        ],
        resources: ['*']
      })
    ]);

    users.forEach((user, index) => {
      const profileName = `claude-sonnet4-${user}`;

      const create = new AwsCustomResource(this, `CreateInferenceProfile${index}`, {
        onCreate: {
          service: 'Bedrock',
          action: 'createInferenceProfile',
          parameters: {
            inferenceProfileName: profileName,
            modelSource: { copyFrom: sourceModelArn },
            tags: [
              { key: 'Owner', value: user },
              { key: 'App', value: appName },
              { key: 'Environment', value: environment }
            ]
          },
          physicalResourceId: PhysicalResourceId.of(profileName),
        },
        policy: customResourcePolicy,
        installLatestAwsSdk: false,
      });

      new cdk.CfnOutput(this, `InferenceProfileName${index}`, {
        value: profileName,
      });
    });
  }
}
