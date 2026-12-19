//
//  CGAPICommunicator.m
//  ChatGPT
//
//  Created by XML on 1/13/25.
//  Copyright (c) 2025 XML. All rights reserved.
//

#import "CGAPICommunicator.h"

static void CGBeginAPIRequest(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:@"THINK STATUS" object:nil];
        [UIApplication sharedApplication].networkActivityIndicatorVisible = YES;
    });
}

static void CGFinishAPIRequestWithError(NSString *message, BOOL showAlert) {
    NSString *safeMessage = (message.length > 0)
        ? message
        : @"The API returned an unexpected response. Please try again.";

    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication sharedApplication].networkActivityIndicatorVisible = NO;
        [NSNotificationCenter.defaultCenter postNotificationName:@"CANCEL LOAD" object:nil];

        CGMessage *visualError = [CGAPIHelper loopErrorBack:safeMessage];
        [NSNotificationCenter.defaultCenter postNotificationName:@"AI RESPONSE" object:visualError];

        if (showAlert) {
            [CGAPIHelper alert:@"API request failed" withMessage:safeMessage];
        }
    });
}

static NSDictionary *CGParseAPIResponse(NSData *data, NSError **parseError) {
    if (data.length == 0) {
        return nil;
    }

    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:parseError];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    return (NSDictionary *)parsed;
}

static NSString *CGAPIErrorMessage(NSDictionary *payload, NSInteger statusCode) {
    id errorValue = payload[@"error"];
    if ([errorValue isKindOfClass:[NSDictionary class]]) {
        id message = errorValue[@"message"];
        if ([message isKindOfClass:[NSString class]] && [message length] > 0) {
            return (NSString *)message;
        }
    }

    if (statusCode < 200 || statusCode >= 300) {
        return [NSString stringWithFormat:@"The API returned HTTP %ld.", (long)statusCode];
    }
    return nil;
}

static NSInteger CGHTTPStatusCode(NSURLResponse *response) {
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        return [(NSHTTPURLResponse *)response statusCode];
    }
    return 200;
}

@implementation CGAPICommunicator

+ (void)createChatCompletionwithContent:(NSMutableArray *)content {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        CGBeginAPIRequest();

        NSURL *endpoint = [NSURL URLWithString:[NSString stringWithFormat:@"%@/v1/chat/completions", domain]];
        if (endpoint == nil) {
            CGFinishAPIRequestWithError(@"The chat API endpoint is invalid.", NO);
            return;
        }

        NSString *credential = apiKey;
        if (![credential isKindOfClass:[NSString class]] || credential.length == 0) {
            CGFinishAPIRequestWithError(@"No API key is configured. Add your API key in the app settings and try again.", NO);
            return;
        }

        NSMutableArray *messagesArray = [NSMutableArray array];
        for (CGMessage *message in content) {
            if (message.type == 2 && message.imageHash != nil) {
                continue;
            }

            NSMutableDictionary *messageDict = [NSMutableDictionary dictionary];
            [messageDict setObject:(message.role ?: @"user") forKey:@"role"];

            NSMutableArray *contentArray = [NSMutableArray array];
            if (message.content && message.content.length > 0) {
                NSDictionary *textContentDict = @{
                    @"type": @"text",
                    @"text": message.content
                };
                [contentArray addObject:textContentDict];
            }
            if (message.imageHash && message.imageHash.length > 0) {
                NSDictionary *imageContentDict = @{
                    @"type": @"image_url",
                    @"image_url": @{
                        @"url": [NSString stringWithFormat:@"data:image/jpeg;base64,%@", message.imageHash]
                    }
                };
                [contentArray addObject:imageContentDict];
            }

            [messageDict setObject:contentArray forKey:@"content"];
            [messagesArray addObject:messageDict];
        }

        NSString *model = [[NSUserDefaults standardUserDefaults] objectForKey:@"c-aiModel"];
        if (![model isKindOfClass:[NSString class]] || model.length == 0) {
            [CGAPIHelper alert:@"Missing Model" withMessage:@"Please re-check your model settings. Your model was set back to 'gpt-4o-mini' for this session."];
            model = @"gpt-4o-mini";
        }

        NSDictionary *body = @{
            @"model": model,
            @"messages": messagesArray
        };

        NSError *serializationError = nil;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:body options:0 error:&serializationError];
        if (jsonData == nil) {
            CGFinishAPIRequestWithError(serializationError.localizedDescription ?: @"The request could not be encoded as JSON.", NO);
            return;
        }

        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:endpoint];
        request.HTTPMethod = @"POST";
        request.HTTPBody = jsonData;
        request.timeoutInterval = 60.0;
        request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
        [request setValue:[NSString stringWithFormat:@"Bearer %@", credential] forHTTPHeaderField:@"Authorization"];

        NSURLResponse *response = nil;
        NSError *networkError = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request
                                             returningResponse:&response
                                                         error:&networkError];
        if (data == nil) {
            NSString *message = networkError.localizedDescription ?: @"The chat request failed before a response was received.";
            CGFinishAPIRequestWithError(message, NO);
            return;
        }

        NSError *parseError = nil;
        NSDictionary *parsedResponse = CGParseAPIResponse(data, &parseError);
        if (parsedResponse == nil) {
            NSString *message = parseError.localizedDescription ?: @"The chat API returned invalid or empty JSON.";
            CGFinishAPIRequestWithError(message, NO);
            return;
        }

        NSInteger statusCode = CGHTTPStatusCode(response);
        NSString *apiError = CGAPIErrorMessage(parsedResponse, statusCode);
        if (apiError != nil) {
            CGFinishAPIRequestWithError(apiError, YES);
            return;
        }

        NSArray *choices = parsedResponse[@"choices"];
        NSDictionary *firstChoice = ([choices isKindOfClass:[NSArray class]] && choices.count > 0)
            ? choices[0]
            : nil;
        NSDictionary *messageDict = ([firstChoice isKindOfClass:[NSDictionary class]])
            ? firstChoice[@"message"]
            : nil;
        if (![messageDict isKindOfClass:[NSDictionary class]] ||
            ![messageDict[@"content"] isKindOfClass:[NSString class]]) {
            CGFinishAPIRequestWithError(@"The chat API response did not contain a valid assistant message.", NO);
            return;
        }

        CGMessage *convertedMessage = [CGAPIHelper convertTextCompletionResponse:parsedResponse];
        if (convertedMessage == nil) {
            CGFinishAPIRequestWithError(@"The chat API response could not be converted into a message.", NO);
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            [UIApplication sharedApplication].networkActivityIndicatorVisible = NO;
            [NSNotificationCenter.defaultCenter postNotificationName:@"AI RESPONSE" object:convertedMessage];
        });
    });
}

+ (void)createImageGenerationWithContent:(NSString *)content {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        CGBeginAPIRequest();

        NSURL *endpoint = [NSURL URLWithString:[NSString stringWithFormat:@"%@/v1/images/generations", domain]];
        if (endpoint == nil) {
            CGFinishAPIRequestWithError(@"The image API endpoint is invalid.", NO);
            return;
        }

        NSString *credential = apiKey;
        if (![credential isKindOfClass:[NSString class]] || credential.length == 0) {
            CGFinishAPIRequestWithError(@"No API key is configured. Add your API key in the app settings and try again.", NO);
            return;
        }

        NSString *model = [[NSUserDefaults standardUserDefaults] objectForKey:@"i-aiModel"];
        if (![model isKindOfClass:[NSString class]] || model.length == 0) {
            [CGAPIHelper alert:@"Missing Model" withMessage:@"Please re-check your model settings. Your model was set back to 'dall-e-3' for this session."];
            model = @"dall-e-3";
        }

        NSDictionary *body = @{
            @"model": model,
            @"prompt": content ?: @"",
            @"n": @1,
            @"size": @"1024x1024",
            @"response_format": @"b64_json"
        };

        NSError *serializationError = nil;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:body options:0 error:&serializationError];
        if (jsonData == nil) {
            CGFinishAPIRequestWithError(serializationError.localizedDescription ?: @"The image request could not be encoded as JSON.", NO);
            return;
        }

        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:endpoint];
        request.HTTPMethod = @"POST";
        request.HTTPBody = jsonData;
        request.timeoutInterval = 120.0;
        request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
        [request setValue:[NSString stringWithFormat:@"Bearer %@", credential] forHTTPHeaderField:@"Authorization"];

        NSURLResponse *response = nil;
        NSError *networkError = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request
                                             returningResponse:&response
                                                         error:&networkError];
        if (data == nil) {
            NSString *message = networkError.localizedDescription ?: @"The image request failed before a response was received.";
            CGFinishAPIRequestWithError(message, NO);
            return;
        }

        NSError *parseError = nil;
        NSDictionary *parsedResponse = CGParseAPIResponse(data, &parseError);
        if (parsedResponse == nil) {
            NSString *message = parseError.localizedDescription ?: @"The image API returned invalid or empty JSON.";
            CGFinishAPIRequestWithError(message, NO);
            return;
        }

        NSInteger statusCode = CGHTTPStatusCode(response);
        NSString *apiError = CGAPIErrorMessage(parsedResponse, statusCode);
        if (apiError != nil) {
            CGFinishAPIRequestWithError(apiError, YES);
            return;
        }

        NSArray *images = parsedResponse[@"data"];
        NSDictionary *firstImage = ([images isKindOfClass:[NSArray class]] && images.count > 0)
            ? images[0]
            : nil;
        if (![firstImage isKindOfClass:[NSDictionary class]] ||
            ![firstImage[@"b64_json"] isKindOfClass:[NSString class]] ||
            [firstImage[@"b64_json"] length] == 0) {
            CGFinishAPIRequestWithError(@"The image API response did not contain an encoded image.", NO);
            return;
        }

        CGMessage *convertedMessage = [CGAPIHelper convertImageGenerationResponse:parsedResponse];
        if (convertedMessage == nil || convertedMessage.imageAttachment == nil) {
            CGFinishAPIRequestWithError(@"The image API returned data that could not be decoded as an image.", NO);
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            [UIApplication sharedApplication].networkActivityIndicatorVisible = NO;
            [NSNotificationCenter.defaultCenter postNotificationName:@"AI RESPONSE" object:convertedMessage];
        });
    });
}

@end
