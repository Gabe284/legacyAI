//
//  ChatGPTTests.m
//  ChatGPTTests
//
//  Created by XML on 1/13/25.
//  Copyright (c) 2025 XML. All rights reserved.
//

#import <XCTest/XCTest.h>
#import "../ChatGPT/Classes/API/CGAPIHelper.h"

@interface ChatGPTTests : XCTestCase
@end

@implementation ChatGPTTests

- (void)testTextConverterRejectsMissingChoices {
    NSDictionary *payload = @{ @"choices": @[] };
    XCTAssertNil([CGAPIHelper convertTextCompletionResponse:payload]);
}

- (void)testTextConverterRejectsUnexpectedResponseTypes {
    NSDictionary *payload = @{ @"choices": @[ @"not-a-choice-dictionary" ] };
    XCTAssertNil([CGAPIHelper convertTextCompletionResponse:payload]);
}

- (void)testTextConverterRejectsNonStringAssistantContent {
    NSDictionary *payload = @{
        @"choices": @[
            @{ @"message": @{ @"role": @"assistant", @"content": @42 } }
        ]
    };
    XCTAssertNil([CGAPIHelper convertTextCompletionResponse:payload]);
}

- (void)testTextConverterCreatesAssistantMessage {
    NSDictionary *payload = @{
        @"choices": @[
            @{ @"message": @{ @"role": @"assistant", @"content": @"Legacy client test response" } }
        ]
    };

    CGMessage *message = [CGAPIHelper convertTextCompletionResponse:payload];
    XCTAssertNotNil(message);
    XCTAssertEqualObjects(message.content, @"Legacy client test response");
    XCTAssertEqualObjects(message.role, @"assistant");
    XCTAssertEqual(message.type, 2);
}

- (void)testImageConverterRejectsMissingImageData {
    NSDictionary *payload = @{ @"data": @[] };
    XCTAssertNil([CGAPIHelper convertImageGenerationResponse:payload]);
}

- (void)testImageConverterRejectsNonStringBase64 {
    NSDictionary *payload = @{
        @"data": @[ @{ @"b64_json": @42 } ]
    };
    XCTAssertNil([CGAPIHelper convertImageGenerationResponse:payload]);
}

- (void)testImageConverterRejectsInvalidBase64 {
    NSDictionary *payload = @{
        @"data": @[ @{ @"b64_json": @"%%%%not-valid%%%%" } ]
    };
    XCTAssertNil([CGAPIHelper convertImageGenerationResponse:payload]);
}

@end
