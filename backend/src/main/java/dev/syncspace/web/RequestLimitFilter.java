package dev.syncspace.web;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletException;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
public class RequestLimitFilter extends OncePerRequestFilter {
    private static final long LIMIT = 512 * 1024;
    public static class BodyTooLarge extends IOException { private static final long serialVersionUID = 1L; }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) { return !request.getRequestURI().substring(request.getContextPath().length()).startsWith("/api/"); }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws IOException, ServletException {
        if (request.getContentLengthLong() > LIMIT) {
            response.setStatus(413);
            response.setContentType("application/problem+json");
            response.getWriter().write("{\"status\":413,\"detail\":\"Request body is too large.\"}");
            return;
        }
        chain.doFilter(new HttpServletRequestWrapper(request) {
            private ServletInputStream bounded;
            @Override public ServletInputStream getInputStream() throws IOException {
                if (bounded == null) {
                    ServletInputStream raw = super.getInputStream();
                    bounded = new ServletInputStream() {
                        private long count;
                        private void add(int n) throws BodyTooLarge { if (n > 0 && (count += n) > LIMIT) throw new BodyTooLarge(); }
                        @Override public int read() throws IOException { int next = raw.read(); add(next >= 0 ? 1 : 0); return next; }
                        @Override public int read(byte[] bytes,int offset,int length) throws IOException { int n = raw.read(bytes,offset,length); add(n); return n; }
                        @Override public boolean isFinished() { return raw.isFinished(); }
                        @Override public boolean isReady() { return raw.isReady(); }
                        @Override public void setReadListener(ReadListener listener) { raw.setReadListener(listener); }
                    };
                }
                return bounded;
            }
        },response);
    }
}
