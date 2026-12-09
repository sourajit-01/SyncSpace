package dev.syncspace.web;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;

@RestControllerAdvice
public class ApiErrors {
    public static class ApiException extends RuntimeException {
        private static final long serialVersionUID = 1L;
        final HttpStatus status;
        public ApiException(HttpStatus status, String detail) { super(detail); this.status = status; }
    }
    @ExceptionHandler(ApiException.class)
    ProblemDetail handle(ApiException e) { return ProblemDetail.forStatusAndDetail(e.status,e.getMessage()); }

    @ExceptionHandler({MethodArgumentNotValidException.class, HttpMessageNotReadableException.class, MethodArgumentTypeMismatchException.class})
    ProblemDetail invalid(Exception e) {
        for (Throwable cause=e; cause!=null; cause=cause.getCause()) {
            if (cause instanceof RequestLimitFilter.BodyTooLarge)
                return ProblemDetail.forStatusAndDetail(HttpStatus.PAYLOAD_TOO_LARGE,"Request body is too large.");
        }
        return ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST,"The request did not match the API schema.");
    }
}
